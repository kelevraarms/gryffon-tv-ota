$repo = "C:\Dev\gryffon-tv-ota"
$m3uPath = Join-Path $repo "gryffon-sports.m3u"
$outPath = Join-Path $repo "gryffon-epg.xml"

# 1. Extract all unique tvg-id values from your master playlist
if (-not (Test-Path $m3uPath)) {
    Write-Error "Playlist not found at $m3uPath"
    exit 1
}

$tvgIds = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($line in Get-Content $m3uPath) {
    if ($line -match 'tvg-id="([^"]+)"') {
        $rawId = $matches[1].Trim()
        if ($rawId) {
            [void]$tvgIds.Add($rawId)
            # Also track the base ID without @SD/@HD suffix in case the EPG omits it
            $baseId = ($rawId -split '@')[0]
            [void]$tvgIds.Add($baseId)
        }
    }
}
Write-Host "Loaded $($tvgIds.Count) channel ID match keys from gryffon-sports.m3u" -ForegroundColor Cyan

# 2. Target country XMLTV feeds (handles both .xml and .xml.gz)
$epgFeeds = @(
    "https://iptv-org.github.io/epg/guides/us.xml",
    "https://iptv-epg.org/files/epg-gb.xml.gz",
    "https://iptv-epg.org/files/epg-es.xml.gz",
    "https://iptv-epg.org/files/epg-ca.xml.gz",
    "https://iptv-epg.org/files/epg-au.xml.gz",
    "https://iptv-epg.org/files/epg-mx.xml.gz",
    "https://iptv-epg.org/files/epg-ar.xml.gz",
    "https://iptv-epg.org/files/epg-cl.xml.gz",
    "https://iptv-epg.org/files/epg-co.xml.gz",
    "https://iptv-epg.org/files/epg-pe.xml.gz",
    "https://iptv-epg.org/files/epg-br.xml.gz",
    "https://iptv-epg.org/files/epg-fr.xml.gz",
    "https://iptv-epg.org/files/epg-it.xml.gz",
    "https://iptv-epg.org/files/epg-de.xml.gz",
    "https://iptv-epg.org/files/epg-at.xml.gz",
    "https://iptv-epg.org/files/epg-cz.xml.gz",
    "https://iptv-epg.org/files/epg-ph.xml.gz",
    "https://iptv-epg.org/files/epg-sa.xml.gz",
    "https://iptv-epg.org/files/epg-ru.xml.gz"
)

# 3. Prepare output XML writer
$settings = New-Object System.Xml.XmlWriterSettings
$settings.Indent = $false
$settings.Encoding = New-Object System.Text.UTF8Encoding($false)
$writer = [System.Xml.XmlWriter]::Create($outPath, $settings)
$writer.WriteStartDocument()
$writer.WriteStartElement("tv")
$writer.WriteAttributeString("generator-info-name", "Gryffon Sports EPG Merger")

$matchedChannels = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
$programmeCount = 0

function Get-XmlStream([string]$url) {
    $tempFile = [System.IO.Path]::GetTempFileName()
    try {
        Invoke-WebRequest -Uri $url -OutFile $tempFile -TimeoutSec 30 -UseBasicParsing
        if ($url.ToLower().EndsWith(".gz")) {
            $fs = [System.IO.File]::OpenRead($tempFile)
            $gz = New-Object System.IO.Compression.GZipStream($fs, [System.IO.Compression.CompressionMode]::Decompress)
            $ms = New-Object System.IO.MemoryStream
            $gz.CopyTo($ms)
            $gz.Dispose()
            $fs.Dispose()
            $ms.Position = 0
            Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
            return $ms
        } else {
            $bytes = [System.IO.File]::ReadAllBytes($tempFile)
            Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
            return (New-Object System.IO.MemoryStream(,$bytes))
        }
    } catch {
        Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
        throw $_
    }
}

$readerSettings = New-Object System.Xml.XmlReaderSettings
$readerSettings.DtdProcessing = [System.Xml.DtdProcessing]::Ignore

foreach ($url in $epgFeeds) {
    Write-Host "Fetching: $url ..." -NoNewline
    $stream = $null
    try {
        $stream = Get-XmlStream $url
        $reader = [System.Xml.XmlReader]::Create($stream, $readerSettings)
        $feedMatches = 0

        while ($reader.Read()) {
            if ($reader.NodeType -eq [System.Xml.XmlNodeType]::Element) {
                if ($reader.Name -eq "channel") {
                    $id = $reader.GetAttribute("id")
                    if ($id -and $tvgIds.Contains($id) -and -not $matchedChannels.Contains($id)) {
                        [void]$matchedChannels.Add($id)
                        $nodeXml = $reader.ReadOuterXml()
                        $writer.WriteRaw($nodeXml)
                        $feedMatches++
                    }
                } elseif ($reader.Name -eq "programme") {
                    $ch = $reader.GetAttribute("channel")
                    if ($ch -and $tvgIds.Contains($ch)) {
                        $nodeXml = $reader.ReadOuterXml()
                        $writer.WriteRaw($nodeXml)
                        $programmeCount++
                    }
                }
            }
        }
        $reader.Dispose()
        Write-Host " OK ($feedMatches channels matched)" -ForegroundColor Green
    } catch {
        Write-Host " SKIPPED ($($_.Exception.Message))" -ForegroundColor Yellow
    } finally {
        if ($stream) { $stream.Dispose() }
    }
}

$writer.WriteEndElement()
$writer.WriteEndDocument()
$writer.Close()

$sizeKB = [Math]::Round((Get-Item $outPath).Length / 1KB, 1)
Write-Host "`nBuilt $outPath ($sizeKB KB) | $($matchedChannels.Count) channels | $programmeCount programmes" -ForegroundColor Green

# 4. Push updated guide to GitHub
Set-Location $repo
git add gryffon-epg.xml update-epg.ps1
git commit -m "Update merged gryffon-epg.xml"
git push origin main

Write-Host "`nRaw EPG URL for Settings > Sports Sources:" -ForegroundColor Cyan
Write-Host "https://raw.githubusercontent.com/kelevraarms/gryffon-tv-ota/main/gryffon-epg.xml"
