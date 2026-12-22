[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$rscript = Get-Command Rscript -ErrorAction Stop
Write-Host "Using Rscript: $($rscript.Source)"

$installCode = 'install.packages(c("jsonlite", "digest", "climatol"), repos="https://cloud.r-project.org")'
& $rscript.Source --vanilla -e $installCode
if ($LASTEXITCODE -ne 0) {
    throw "R package installation failed with exit code $LASTEXITCODE"
}

$version = & $rscript.Source --vanilla -e 'cat(as.character(packageVersion("climatol")))'
if ($LASTEXITCODE -ne 0 -or $version.Trim() -ne "4.5.0") {
    throw "Expected CRAN climatol 4.5-0 (R packageVersion normalized to 4.5.0); found '$($version.Trim())'."
}

foreach ($package in @("jsonlite", "digest", "climatol")) {
    & $rscript.Source --vanilla -e "stopifnot(requireNamespace('$package', quietly=TRUE))"
    if ($LASTEXITCODE -ne 0) {
        throw "Required R package '$package' is not available."
    }
}
Write-Host "METRA CLIMATOL runtime ready (CRAN 4.5-0)."
