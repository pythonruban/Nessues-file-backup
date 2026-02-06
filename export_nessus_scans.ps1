# Bypass SSL certificate validation (for PowerShell 5.x)
Add-Type @"
using System.Net;
using System.Security.Cryptography.X509Certificates;
public class TrustAllCertsPolicy : ICertificatePolicy {
    public bool CheckValidationResult(
        ServicePoint srvPoint, X509Certificate certificate,
        WebRequest request, int certificateProblem) {
        return true;
    }
}
"@
[System.Net.ServicePointManager]::CertificatePolicy = New-Object TrustAllCertsPolicy

# Your Nessus API keys — replace with your actual keys
$accessKey = "79a79ce485f0e3a86167f2ae24cd051ed2fbb93471601f394f61a92d28ba7b94"
$secretKey = "864cdd7fea0355e7e4ce9c9e5471e1ae6b7310678324745a210ed54bce3e1799"

$headers = @{ "X-ApiKeys" = "accessKey=$accessKey; secretKey=$secretKey" }

# Temporary folder for downloaded scan files
$tempFolder = "$PSScriptRoot\nessus_exports"
if (-not (Test-Path $tempFolder)) {
    New-Item -ItemType Directory -Path $tempFolder | Out-Null
}

# Fetch all scans
Write-Host "Fetching scans..."
$scans = Invoke-RestMethod -Uri https://localhost:8834/scans -Headers $headers

foreach ($scan in $scans.scans) {
    if ($scan.status -eq "completed") {
        Write-Host "Exporting scan:" $scan.name "ID:" $scan.id

        # Request export of the scan in .nessus format
        $export = Invoke-RestMethod `
            -Method POST `
            -Uri "https://localhost:8834/scans/$($scan.id)/export" `
            -Headers $headers `
            -ContentType "application/json" `
            -Body '{"format":"nessus"}'

        Start-Sleep -Seconds 2

        $fileId = $export.file
        if ($null -eq $fileId) {
            Write-Host "❌ Failed to get export file ID for scan: $($scan.name)"
            continue
        }

        $safeName = $scan.name -replace '[\\/:*?"<>|]', '_'
        $outFile = Join-Path $tempFolder "$safeName`_$($scan.id).nessus"

        Write-Host "Downloading export file with ID $fileId to $outFile..."

        Invoke-WebRequest `
            -Uri "https://localhost:8834/scans/$($scan.id)/export/$fileId/download" `
            -Headers $headers `
            -OutFile $outFile

        Write-Host "✅ Downloaded: $outFile"
    }
}

# Destination folder for ZIP file
$zipFolder = "C:\Users\ruban\OneDrive - DigitalTrack Solutions Private Limited\clients\Mawrid"
if (-not (Test-Path $zipFolder)) {
    New-Item -ItemType Directory -Path $zipFolder | Out-Null
}

# Create ZIP file with timestamp
$zipPath = Join-Path $zipFolder "Nessus_Scans_$(Get-Date -Format yyyyMMdd_HHmmss).zip"

Write-Host "Creating ZIP archive at: $zipPath"

Compress-Archive -Path "$tempFolder\*.nessus" -DestinationPath $zipPath -Force

Write-Host "✅ All scans downloaded and zipped successfully!"
Write-Host "ZIP file location: $zipPath"
