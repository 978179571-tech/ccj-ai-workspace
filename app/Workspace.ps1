param([switch]$NoAutoStart, [switch]$SelfTest)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

$script:Root = Split-Path -Parent $PSScriptRoot
$script:SettingsPath = Join-Path $script:Root '.ccj-settings.json'
$script:LogDir = Join-Path $script:Root 'logs'
$script:Docker = Get-Command docker.exe -ErrorAction SilentlyContinue
$script:Operation = $null
$script:Running = $false
$script:DesktopAddress = $null
$script:PendingStart = $false

$defaultFolder = Join-Path $script:Root 'workspace'
if (!(Test-Path -LiteralPath $defaultFolder)) {
    New-Item -ItemType Directory -Path $defaultFolder | Out-Null
}

$settings = [ordered]@{ port = 3100; folder = $defaultFolder; memory = 4; proxy = '' }
if (Test-Path -LiteralPath $script:SettingsPath) {
    try {
        $saved = Get-Content -LiteralPath $script:SettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($key in @('port', 'folder', 'memory', 'proxy')) {
            if ($null -ne $saved.$key) { $settings[$key] = $saved.$key }
        }
    } catch { Write-Warning 'Could not read saved settings. Using defaults.' }
}

$xml = [xml](Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Workspace.xaml') -Raw -Encoding UTF8)
$reader = New-Object System.Xml.XmlNodeReader $xml
$window = [Windows.Markup.XamlReader]::Load($reader)
foreach ($name in @('StatusText','StatusDetail','StatusBadge','AddressText','StartButton','OpenButton','StopButton',
        'FolderBox','PortBox','MemoryBox','ProxyBox','BrowseButton','SaveButton','ClaudeText','InstallButton',
        'RefreshButton','DockerButton','DocsButton','LogBox')) {
    Set-Variable -Name $name -Value $window.FindName($name) -Scope Script
}

$FolderBox.Text = [string]$settings.folder
$PortBox.Text = [string]$settings.port
$MemoryBox.Text = [string]$settings.memory
$ProxyBox.Text = [string]$settings.proxy

function Add-Log([string]$Message) {
    $stamp = Get-Date -Format 'HH:mm:ss'
    $script:LogBox.AppendText("[$stamp] $Message`r`n")
    $script:LogBox.ScrollToEnd()
}

function Read-Settings {
    $port = 0
    $memory = 0
    if (![int]::TryParse($script:PortBox.Text.Trim(), [ref]$port) -or $port -lt 1024 -or $port -gt 65535) {
        throw '端口必须是 1024 到 65535 之间的整数。'
    }
    if (![int]::TryParse($script:MemoryBox.Text.Trim(), [ref]$memory) -or $memory -lt 2 -or $memory -gt 32) {
        throw '内存上限必须是 2 到 32 GB 之间的整数。'
    }
    $folder = $script:FolderBox.Text.Trim()
    if (!(Test-Path -LiteralPath $folder -PathType Container)) { throw '请选择已存在的工作文件夹。' }
    $folder = (Resolve-Path -LiteralPath $folder).Path
    $proxy = $script:ProxyBox.Text.Trim()
    if ($proxy) {
        $uri = $null
        if (![Uri]::TryCreate($proxy, [UriKind]::Absolute, [ref]$uri) -or $uri.Scheme -notin @('http','https') -or $uri.UserInfo) {
            throw '请输入不包含用户名和密码的 http:// 或 https:// 代理地址，或者留空。'
        }
    }
    return [ordered]@{ port = $port; folder = $folder; memory = $memory; proxy = $proxy }
}

function Apply-Settings($values) {
    $env:CCJ_DESKTOP_PORT = [string]$values.port
    $env:CCJ_WORKSPACE_DIR = $values.folder.Replace('\','/')
    $env:CCJ_MEMORY_LIMIT = "$($values.memory)g"
    $env:CCJ_HTTP_PROXY = [string]$values.proxy
    $env:CCJ_HTTPS_PROXY = [string]$values.proxy
}

function Save-Settings {
    $values = Read-Settings
    $json = $values | ConvertTo-Json
    [IO.File]::WriteAllText($script:SettingsPath, $json, (New-Object Text.UTF8Encoding($false)))
    Apply-Settings $values
    $script:Settings = $values
    return $values
}

function Invoke-Docker([string[]]$Arguments) {
    if (!$script:Docker) { return @{ Code = 1; Output = 'Docker CLI is not installed.' } }
    if ($Arguments[0] -eq 'compose') {
        $Arguments = @('compose','--env-file','.env.example') + @($Arguments | Select-Object -Skip 1)
    }
    Push-Location $script:Root
    try {
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $raw = & $script:Docker.Source @Arguments 2>&1
        $exitCode = $LASTEXITCODE
        $ErrorActionPreference = $previous
        return @{ Code = $exitCode; Output = (($raw | ForEach-Object { $_.ToString() }) -join "`n") }
    } finally { Pop-Location }
}

function Set-Status([string]$Title, [string]$Detail, [string]$Color) {
    $script:StatusText.Text = $Title
    $script:StatusDetail.Text = $Detail
    $script:StatusBadge.Background = [Windows.Media.BrushConverter]::new().ConvertFromString($Color)
}

function Set-Buttons {
    $busy = $null -ne $script:Operation -or $script:PendingStart
    $script:StartButton.IsEnabled = !$busy
    $script:OpenButton.IsEnabled = $script:Running -and $null -ne $script:DesktopAddress
    $script:StopButton.IsEnabled = !$busy -and $script:Running
    $script:InstallButton.IsEnabled = !$busy -and $script:Running
    $script:SaveButton.IsEnabled = !$busy
    $script:RefreshButton.IsEnabled = !$busy
}

function Refresh-Status {
    $script:Running = $false
    $script:DesktopAddress = $null
    $script:Docker = Get-Command docker.exe -ErrorAction SilentlyContinue
    $script:AddressText.Text = '127.0.0.1:' + $script:PortBox.Text
    if (!$script:Docker) {
        Set-Status '待安装 Docker' '请先安装 Docker Desktop，并使用 WSL 2 Linux 容器后端。' '#623B25'
        $script:ClaudeText.Text = '等待工作桌面启动'
        Set-Buttons
        return
    }
    $info = Invoke-Docker @('info','--format','{{.OSType}}')
    if ($info.Code -ne 0 -or $info.Output.Trim() -ne 'linux') {
        Set-Status 'Docker 未就绪' '启动 Docker Desktop，等待 Linux 容器引擎就绪。' '#623B25'
        $script:ClaudeText.Text = '等待工作桌面启动'
        Set-Buttons
        return
    }
    $result = Invoke-Docker @('compose','ps','--status','running','-q','workspace')
    if ($result.Code -eq 0 -and $result.Output.Trim()) {
        $script:Running = $true
        $portResult = Invoke-Docker @('compose','port','workspace','3000')
        if ($portResult.Code -eq 0 -and $portResult.Output.Trim() -match '^127\.0\.0\.1:(\d+)$') {
            $script:DesktopAddress = 'http://' + $portResult.Output.Trim()
            $script:AddressText.Text = $portResult.Output.Trim()
        }
        $version = Invoke-Docker @('compose','exec','-T','--user','abc','workspace','/config/.local/bin/claude','--version')
        $script:ClaudeText.Text = if ($version.Code -eq 0) { $version.Output.Trim() } else { '官方客户端尚未安装' }
        Set-Status '工作桌面运行中' '容器已启动，可通过本机浏览器打开 Linux 桌面。' '#185844'
    } else {
        Set-Status '等待启动' 'Docker Linux 引擎运行正常。点击「部署并启动」可创建工作桌面。' '#26364A'
        $script:ClaudeText.Text = '启动桌面后可安装'
    }
    Set-Buttons
}

function Start-Operation([string]$Name, [string[]]$Arguments) {
    if ($script:Operation) { return }
    if (!$script:Docker) { throw '请先安装 Docker Desktop。' }
    if (!(Test-Path -LiteralPath $script:LogDir)) { New-Item -ItemType Directory -Path $script:LogDir | Out-Null }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $out = Join-Path $script:LogDir "$stamp-out.log"
    $err = Join-Path $script:LogDir "$stamp-err.log"
    if ($Arguments[0] -eq 'compose') {
        $Arguments = @('compose','--env-file','.env.example') + @($Arguments | Select-Object -Skip 1)
    }
    $child = Start-Process -FilePath $script:Docker.Source -ArgumentList $Arguments -WorkingDirectory $script:Root `
        -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
    $script:Operation = @{ Name = $Name; Process = $child; Out = $out; Err = $err; Last = '' }
    Set-Status $Name '操作在后台执行，可在下方查看实时日志。' '#264A62'
    Add-Log "$Name 已开始。"
    Set-Buttons
}

function Open-DockerDesktop {
    $candidates = @(
        (Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'),
        (Join-Path $env:ProgramFiles 'Docker\Docker\frontend\Docker Desktop.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\DockerDesktop\Docker Desktop.exe')
    )
    $target = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (!$target) {
        Start-Process 'https://docs.docker.com/desktop/setup/install/windows-install/'
        return $false
    }
    Start-Process -FilePath $target
    return $true
}

function Start-Workspace {
    $null = Save-Settings
    $script:Docker = Get-Command docker.exe -ErrorAction SilentlyContinue
    if (!$script:Docker) {
        Refresh-Status
        Add-Log '需要先安装 Docker Desktop。可从安装说明打开官方安装页面。'
        return
    }
    $info = Invoke-Docker @('info','--format','{{.OSType}}')
    if ($info.Code -ne 0 -or $info.Output.Trim() -ne 'linux') {
        if (Open-DockerDesktop) {
            $script:PendingStart = $true
            $script:StartDeadline = (Get-Date).AddMinutes(3)
            Set-Status '等待 Docker' 'Docker Desktop 正在启动，工作桌面将在引擎就绪后自动部署。' '#264A62'
            Set-Buttons
        }
        return
    }
    Start-Operation '正在部署工作桌面' @('compose','up','-d','--build','workspace')
}

function Report-Error($ErrorRecord) {
    Add-Log $ErrorRecord.Exception.Message
    [void][Windows.MessageBox]::Show($window, $ErrorRecord.Exception.Message, 'CCJ AI Workspace', 'OK', 'Warning')
}

$StartButton.Add_Click({ try { Start-Workspace } catch { Report-Error $_ } })
$OpenButton.Add_Click({ if ($script:DesktopAddress) { Start-Process $script:DesktopAddress } })
$StopButton.Add_Click({ try { Start-Operation '正在停止工作桌面' @('compose','stop','workspace') } catch { Report-Error $_ } })
$InstallButton.Add_Click({ try { Start-Operation '正在安装 Claude Code' @('compose','exec','-T','--user','abc','workspace','/usr/local/bin/ccj-install-claude') } catch { Report-Error $_ } })
$SaveButton.Add_Click({ try { $null = Save-Settings; Add-Log '配置已保存。再次部署时应用新配置。' } catch { Report-Error $_ } })
$RefreshButton.Add_Click({ try { Refresh-Status } catch { Report-Error $_ } })
$BrowseButton.Add_Click({
    $dialog = New-Object Windows.Forms.FolderBrowserDialog
    $dialog.Description = '选择写入 Linux /workspace 的 Windows 文件夹'
    $dialog.SelectedPath = $script:FolderBox.Text
    if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) { $script:FolderBox.Text = $dialog.SelectedPath }
    $dialog.Dispose()
})
$DockerButton.Add_Click({ [void](Open-DockerDesktop) })
$DocsButton.Add_Click({ Start-Process notepad.exe -ArgumentList ('"' + (Join-Path $script:Root 'README.md') + '"') })

try { Apply-Settings (Read-Settings) } catch { Add-Log $_.Exception.Message }
if ($SelfTest) {
    $result = Invoke-Docker @('compose','config','--quiet')
    if ($result.Code -ne 0) { throw $result.Output }
    'XAML loaded; Docker Compose configuration validated.'
    exit 0
}

$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(2)
$timer.Add_Tick({
    if ($script:PendingStart) {
        if ((Get-Date) -ge $script:StartDeadline) {
            $script:PendingStart = $false
            Add-Log 'Docker 启动超时。请打开 Docker Desktop 检查状态后重试。'
            Refresh-Status
        } else {
            $info = Invoke-Docker @('info','--format','{{.OSType}}')
            if ($info.Code -eq 0 -and $info.Output.Trim() -eq 'linux') {
                $script:PendingStart = $false
                Start-Operation '正在部署工作桌面' @('compose','up','-d','--build','workspace')
            }
        }
    }
    if (!$script:Operation) { return }
    $op = $script:Operation
    $tail = @()
    foreach ($path in @($op.Out, $op.Err)) {
        if (Test-Path -LiteralPath $path) { $tail += Get-Content -LiteralPath $path -Tail 50 -ErrorAction SilentlyContinue }
    }
    $text = $tail -join "`r`n"
    if ($text -ne $op.Last) {
        $script:LogBox.Text = $text
        $script:LogBox.ScrollToEnd()
        $op.Last = $text
    }
    if ($op.Process.HasExited) {
        $code = $op.Process.ExitCode
        $script:Operation = $null
        $op.Process.Dispose()
        if ($code -eq 0) { Add-Log "$($op.Name) 完成。" } else { Add-Log "$($op.Name) 失败，退出码 $code。完整日志位于 logs 文件夹。" }
        Refresh-Status
    }
})
$window.Add_ContentRendered({
    Refresh-Status
    $timer.Start()
    if (!$NoAutoStart -and !$script:Running) {
        try { Start-Workspace } catch { Report-Error $_ }
    }
})
$window.Add_Closed({ $timer.Stop() })
[void]$window.ShowDialog()
