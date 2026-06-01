#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Installs Python 3.11 and required libraries for the sawmill monitoring system.

.DESCRIPTION
    This script performs the following tasks:
    1. Checks if Python 3.11 is already installed
    2. Downloads and installs Python 3.11 if not present
    3. Adds Python to the system PATH
    4. Installs required libraries: pycomm3, Pillow, python-dateutil
    5. Verifies the installation

.NOTES
    Author: Sawmill Monitoring Team
    Requires: Administrator privileges
    Libraries: pycomm3, Pillow, python-dateutil
#>

[CmdletBinding()]
param()

# Configuration
$PythonVersion = "3.11.9"
$PythonInstallerUrl = "https://www.python.org/ftp/python/$PythonVersion/python-$PythonVersion-amd64.exe"
$PythonInstallerPath = "$env:TEMP\python-$PythonVersion-amd64.exe"
$RequiredLibraries = @("pycomm3", "Pillow", "python-dateutil")

# Colors for output
function Write-Step {
    param([string]$Message)
    Write-Host "`n[STEP] " -ForegroundColor Cyan -NoNewline
    Write-Host $Message
}

function Write-Success {
    param([string]$Message)
    Write-Host "[OK] " -ForegroundColor Green -NoNewline
    Write-Host $Message
}

function Write-Failure {
    param([string]$Message)
    Write-Host "[FAIL] " -ForegroundColor Red -NoNewline
    Write-Host $Message
}

function Write-Info {
    param([string]$Message)
    Write-Host "[INFO] " -ForegroundColor Yellow -NoNewline
    Write-Host $Message
}

# Function to check if Python 3.11 is installed
function Test-PythonInstalled {
    Write-Step "Checking for existing Python 3.11 installation..."

    # Check common Python locations
    $pythonPaths = @(
        "python",
        "python3",
        "py -3.11",
        "$env:LOCALAPPDATA\Programs\Python\Python311\python.exe",
        "C:\Python311\python.exe",
        "$env:ProgramFiles\Python311\python.exe"
    )

    foreach ($pythonPath in $pythonPaths) {
        try {
            $versionOutput = & cmd /c "$pythonPath --version 2>&1"
            if ($versionOutput -match "Python 3\.11") {
                Write-Success "Found Python 3.11: $versionOutput"

                # Return the working python command
                if ($pythonPath -eq "py -3.11") {
                    return "py -3.11"
                }
                return $pythonPath.Split()[0]
            }
        }
        catch {
            # Continue checking other paths
        }
    }

    # Also try using py launcher
    try {
        $pyOutput = & py -3.11 --version 2>&1
        if ($pyOutput -match "Python 3\.11") {
            Write-Success "Found Python 3.11 via py launcher: $pyOutput"
            return "py -3.11"
        }
    }
    catch {
        # py launcher not available or Python 3.11 not found
    }

    Write-Info "Python 3.11 not found on this system"
    return $null
}

# Function to download Python installer
function Get-PythonInstaller {
    Write-Step "Downloading Python $PythonVersion installer..."

    try {
        # Use TLS 1.2 for secure download
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

        $webClient = New-Object System.Net.WebClient
        $webClient.DownloadFile($PythonInstallerUrl, $PythonInstallerPath)

        if (Test-Path $PythonInstallerPath) {
            $fileSize = (Get-Item $PythonInstallerPath).Length / 1MB
            Write-Success "Downloaded Python installer ($([math]::Round($fileSize, 2)) MB)"
            return $true
        }
    }
    catch {
        Write-Failure "Failed to download Python installer: $_"
        return $false
    }

    return $false
}

# Function to install Python
function Install-Python {
    Write-Step "Installing Python $PythonVersion..."

    # Installation arguments for silent install with PATH
    $installArgs = @(
        "/quiet"
        "InstallAllUsers=1"
        "PrependPath=1"
        "Include_test=0"
        "Include_pip=1"
        "Include_launcher=1"
        "AssociateFiles=1"
    )

    try {
        Write-Info "Running installer (this may take a few minutes)..."
        $process = Start-Process -FilePath $PythonInstallerPath -ArgumentList $installArgs -Wait -PassThru

        if ($process.ExitCode -eq 0) {
            Write-Success "Python $PythonVersion installed successfully"
            return $true
        }
        else {
            Write-Failure "Python installation failed with exit code: $($process.ExitCode)"
            return $false
        }
    }
    catch {
        Write-Failure "Error during Python installation: $_"
        return $false
    }
    finally {
        # Clean up installer
        if (Test-Path $PythonInstallerPath) {
            Remove-Item $PythonInstallerPath -Force
            Write-Info "Cleaned up installer file"
        }
    }
}

# Function to refresh environment variables
function Update-EnvironmentPath {
    Write-Step "Refreshing environment PATH..."

    $machinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path = "$machinePath;$userPath"

    Write-Success "Environment PATH updated"
}

# Function to get the correct pip command
function Get-PipCommand {
    param([string]$PythonCommand)

    if ($PythonCommand -eq "py -3.11") {
        return "py -3.11 -m pip"
    }
    else {
        return "$PythonCommand -m pip"
    }
}

# Function to upgrade pip
function Update-Pip {
    param([string]$PythonCommand)

    Write-Step "Upgrading pip to latest version..."

    $pipCommand = Get-PipCommand -PythonCommand $PythonCommand

    try {
        $upgradeOutput = Invoke-Expression "$pipCommand install --upgrade pip 2>&1"
        Write-Success "pip upgraded successfully"
        return $true
    }
    catch {
        Write-Failure "Failed to upgrade pip: $_"
        return $false
    }
}

# Function to install required libraries
function Install-RequiredLibraries {
    param([string]$PythonCommand)

    Write-Step "Installing required libraries..."

    $pipCommand = Get-PipCommand -PythonCommand $PythonCommand
    $allSuccess = $true

    foreach ($library in $RequiredLibraries) {
        Write-Info "Installing $library..."

        try {
            $installOutput = Invoke-Expression "$pipCommand install $library 2>&1"

            if ($LASTEXITCODE -eq 0 -or $installOutput -match "Successfully installed|Requirement already satisfied") {
                Write-Success "$library installed successfully"
            }
            else {
                Write-Failure "Failed to install $library"
                $allSuccess = $false
            }
        }
        catch {
            Write-Failure "Error installing $library : $_"
            $allSuccess = $false
        }
    }

    return $allSuccess
}

# Function to verify installation
function Test-Installation {
    param([string]$PythonCommand)

    Write-Step "Verifying installation..."

    $allPassed = $true

    # Verify Python
    Write-Info "Checking Python..."
    try {
        $pythonVersion = Invoke-Expression "$PythonCommand --version 2>&1"
        if ($pythonVersion -match "Python 3\.11") {
            Write-Success "Python verified: $pythonVersion"
        }
        else {
            Write-Failure "Python verification failed"
            $allPassed = $false
        }
    }
    catch {
        Write-Failure "Could not verify Python: $_"
        $allPassed = $false
    }

    # Verify pip
    $pipCommand = Get-PipCommand -PythonCommand $PythonCommand
    Write-Info "Checking pip..."
    try {
        $pipVersion = Invoke-Expression "$pipCommand --version 2>&1"
        Write-Success "pip verified: $pipVersion"
    }
    catch {
        Write-Failure "Could not verify pip: $_"
        $allPassed = $false
    }

    # Verify each library
    foreach ($library in $RequiredLibraries) {
        Write-Info "Checking $library..."

        # Map library names to import names
        $importName = switch ($library) {
            "python-dateutil" { "dateutil" }
            "Pillow" { "PIL" }
            default { $library }
        }

        try {
            $testScript = "import $importName; print(f'$library version: ' + getattr($importName, '__version__', 'installed'))"
            $result = Invoke-Expression "$PythonCommand -c `"$testScript`" 2>&1"

            if ($LASTEXITCODE -eq 0) {
                Write-Success "$library verified: $result"
            }
            else {
                Write-Failure "$library import failed: $result"
                $allPassed = $false
            }
        }
        catch {
            Write-Failure "Could not verify $library : $_"
            $allPassed = $false
        }
    }

    return $allPassed
}

# Main script execution
function Main {
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "  Sawmill Monitoring System Installer" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "This script will install Python 3.11 and the following libraries:"
    Write-Host "  - pycomm3 (Allen-Bradley PLC communication)"
    Write-Host "  - Pillow (Image processing)"
    Write-Host "  - python-dateutil (Date/time utilities)"
    Write-Host ""

    # Check for existing Python installation
    $pythonCommand = Test-PythonInstalled

    if (-not $pythonCommand) {
        # Download Python
        if (-not (Get-PythonInstaller)) {
            Write-Failure "Could not download Python installer. Please check your internet connection."
            exit 1
        }

        # Install Python
        if (-not (Install-Python)) {
            Write-Failure "Python installation failed. Please try manual installation."
            exit 1
        }

        # Refresh PATH
        Update-EnvironmentPath

        # Re-check Python installation
        $pythonCommand = Test-PythonInstalled

        if (-not $pythonCommand) {
            Write-Failure "Python installation could not be verified. Please restart your terminal and try again."
            exit 1
        }
    }

    # Upgrade pip
    Update-Pip -PythonCommand $pythonCommand

    # Install required libraries
    if (-not (Install-RequiredLibraries -PythonCommand $pythonCommand)) {
        Write-Failure "Some libraries failed to install. Please check the output above."
        exit 1
    }

    # Verify installation
    Write-Host ""
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "  Installation Verification" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan

    if (Test-Installation -PythonCommand $pythonCommand) {
        Write-Host ""
        Write-Host "============================================" -ForegroundColor Green
        Write-Host "  Installation Complete!" -ForegroundColor Green
        Write-Host "============================================" -ForegroundColor Green
        Write-Host ""
        Write-Host "All components have been successfully installed and verified."
        Write-Host "You can now run your sawmill monitoring system."
        Write-Host ""
        Write-Host "Python command: $pythonCommand" -ForegroundColor Yellow
        exit 0
    }
    else {
        Write-Host ""
        Write-Host "============================================" -ForegroundColor Red
        Write-Host "  Installation Incomplete" -ForegroundColor Red
        Write-Host "============================================" -ForegroundColor Red
        Write-Host ""
        Write-Host "Some components could not be verified. Please review the errors above."
        exit 1
    }
}

# Run the main function
Main
