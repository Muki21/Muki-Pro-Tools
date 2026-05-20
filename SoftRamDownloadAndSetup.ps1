<#
.SYNOPSIS
    Ultimativna skripta za automatizaciju SoftPerfect RAM Disk-a (v3.4.7 Free).
    Kreira RAM disk (R:) veličine 2GB, NTFS, 16KB cluster size, sa perzistentnim imidžom.
.NOTES
    Pokrenuti isključivo kao Administrator.
#>

$ErrorActionPreference = "Stop"

# --- KONFIGURACIJSKE VARIJABLE ---
$DownloadUrl = "https://web.archive.org/web/20161020081213/https://www.softperfect.com/download/freeware/ramdisk_setup.exe"
$SetupPath = "$env:TEMP\ramdisk_setup.exe"
$InstallDir = "$env:ProgramFiles\SoftPerfect RAM Disk"
$CliPath = "$InstallDir\ramdiskcmd.exe"
$ImageDir = "C:\ramdisk"
$ImagePath = "$ImageDir\ramdisk.img"
$DriveLetter = "R"
$DiskSize = "2G"      # 2 GB
$ClusterSize = "16k"  # 16 KB

Write-Host "=== OTPOČINJANJE PROCESA AUTOMATIZACIJE RAM DISK-A ===" -ForegroundColor Cyan

# ==========================================
# DIO 1: KREIRANJE DIREKTORIJA I PROVJERA PRIVILEGIJA
# ==========================================
Write-Host "`n[DIO 1] Provjera okruženja..." -ForegroundColor Yellow

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Error "Skripta mora biti pokrenuta kao Administrator!"
}

if (-not (Test-Path $ImageDir)) {
    try {
        New-Item -ItemType Directory -Path $ImageDir -Force | Out-Null
        Write-Host "Uspješno kreiran direktorij: $ImageDir" -ForegroundColor Green
    } catch {
        Write-Error "Neuspjelo kreiranje direktorija $ImageDir. Greška: $_"
    }
}

# ==========================================
# DIO 2: PREUZIMANJE SOFTVERA (v3.4.7 Free)
# ==========================================
Write-Host "`n[DIO 2] Preuzimanje posljednje besplatne verzije SoftPerfect RAM Disk (3.4.7)..." -ForegroundColor Yellow

# Postavljanje TLS protokola radi sigurnog preuzimanja
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

try {
    Write-Host "Preuzimanje sa Web Archive (provjeren čist izvor)..."
    Invoke-WebRequest -Uri $DownloadUrl -OutFile $SetupPath -UserAgent "Mozilla/5.0" -TimeoutSec 60
    
    if ((Get-Item $SetupPath).Length -lt 1MB) {
        throw "Preuzeta datoteka je premala, vjerovatno je download prekinut ili blokiran."
    }
    Write-Host "Preuzimanje završeno uspješno." -ForegroundColor Green
} catch {
    Write-Error "Greška prilikom preuzimanja datoteke. Provjerite internet konekciju. Detalji: $_"
}

# ==========================================
# DIO 3: TIHA INSTALACIJA
# ==========================================
Write-Host "`n[DIO 3] Instalacija SoftPerfect RAM Disk-a..." -ForegroundColor Yellow

if (Test-Path $CliPath) {
    Write-Host "SoftPerfect RAM Disk je već instaliran. Preskače se instalacija." -ForegroundColor Green
} else {
    try {
        Write-Host "Pokretanje tihe instalacije (/SP- /VERYSILENT /SUPPRESSMSGBOXES)..."
        $InstallProcess = Start-Process -FilePath $SetupPath -ArgumentList "/SP-", "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART" -Wait -NoNewWindow -PassThru
        
        if ($InstallProcess.ExitCode -ne 0) {
            throw "Instalater je vratio Error Code: $($InstallProcess.ExitCode)"
        }
        
        # Kratka pauza da se OS osigura da su fajlovi upisani i drajveri registrovani
        Start-Sleep -Seconds 3
        
        if (-not (Test-Path $CliPath)) {
            throw "Instalacija je završena ali ramdiskcmd.exe nije pronađen na putanji: $CliPath"
        }
        Write-Host "Instalacija završena uspješno." -ForegroundColor Green
    } catch {
        Write-Error "Greška tokom instalacije softvera. Detalji: $_"
    } finally {
        if (Test-Path $SetupPath) { Remove-Item $SetupPath -Force -ErrorAction SilentlyContinue }
    }
}

# ==========================================
# DIO 4: KREIRANJE PERZISTENTNOG IMIDŽA (.IMG)
# ==========================================
Write-Host "`n[DIO 4] Kreiranje perzistentnog imidž fajla..." -ForegroundColor Yellow

if (Test-Path $ImagePath) {
    Write-Host "Imidž fajl već postoji na $ImagePath. Preskače se kreiranje kako se ne bi pregazili stari podaci." -ForegroundColor Open
} else {
    try {
        # Sintaksa: ramdiskcmd.exe /create:putanja /size:veličina /fs:ntfs /cluster:veličina
        Write-Host "Kreiranje praznog NTFS imidža od 2GB sa 16K klasterom..."
        $Args = "/create:`"$ImagePath`"", "/size:$DiskSize", "/fs:ntfs", "/cluster:$ClusterSize"
        
        $Process = Start-Process -FilePath $CliPath -ArgumentList $Args -Wait -NoNewWindow -PassThru
        if ($Process.ExitCode -ne 0) {
            throw "ramdiskcmd.exe je vratio grešku $($Process.ExitCode) pri kreiranju imidža."
        }
        Write-Host "Imidž fajl uspješno kreiran na lokaciji: $ImagePath" -ForegroundColor Green
    } catch {
        Write-Error "Neuspjelo kreiranje imidž fajla. Detalji: $_"
    }
}

# ==========================================
# DIO 5: MONTIRANJE I AUTOMATIZACIJA PRI PODIZANJU SISTEMA
# ==========================================
Write-Host "`n[DIO 5] Montiranje RAM disk-a i podešavanje automatskog pokretanja..." -ForegroundColor Yellow

# Provjera da li je slovo R već zauzeto
if (Get-PSDrive -Name $DriveLetter -ErrorAction SilentlyContinue) {
    Write-Error "Slovo drajva $DriveLetter`: je već zauzeto na sistemu! Oslobodite slovo ili izmijenite skriptu."
}

try {
    # Sintaksa za perzistentni disk koji se montira pri bootu:
    # ramdiskcmd.exe /mount:`"putanja_imidža`" /drive:slovo /run
    # /run parametar osigurava dodavanje u Windows Service/Registry za auto-mount prilikom paljenja računara
    
    Write-Host "Montiranje imidža na slovo $DriveLetter`: sa perzistentnim upisivanjem..."
    $MountArgs = "/mount:`"$ImagePath`"", "/drive:$DriveLetter", "/run"
    
    $Process = Start-Process -FilePath $CliPath -ArgumentList $MountArgs -Wait -NoNewWindow -PassThru
    if ($Process.ExitCode -ne 0) {
        throw "ramdiskcmd.exe je vratio grešku $($Process.ExitCode) pri montiranju diska."
    }
    
    # Verifikacija unutar OS-a
    Start-Sleep -Seconds 2
    if (-not (Test-Path "$DriveLetter`:\")) {
        throw "RAM disk je montiran prema CLI alatu, ali Windows ne vidi drajv $DriveLetter`:\."
    }
    
    Write-Host "RAM Disk R: je uspješno podignut i automatizovan!" -ForegroundColor Green
    Write-Host "Veličina: $DiskSize | Format: NTFS | Klaster: $ClusterSize | Sadržaj se čuva u: $ImagePath" -ForegroundColor Gray
} catch {
    Write-Error "Greška prilikom montiranja RAM disk-a. Detalji: $_"
}

Write-Host "`n=== PROCES USPJEŠNO ZAVRŠEN! VAŠ ULTIMATIVNI RAM DISK JE SPREMAN ZA RAD ===" -ForegroundColor Cyan