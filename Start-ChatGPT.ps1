[CmdletBinding()]
param(
    [string]$ProxyUrl,
    [string]$ProxyClient,
    [string]$ChatGPTExe,
    [switch]$Web,
    [switch]$Measure
)
$ErrorActionPreference = 'Stop'

function Get-LocalProxy([string]$value) {
    if (!$value) {
        $settings = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        if ($settings.ProxyEnable) {
            $server = [string]$settings.ProxyServer
            if ($server -match '(?:^|;)\s*https=([^;]+)') { $value = $Matches[1] }
            elseif ($server -match '(?:^|;)\s*http=([^;]+)') { $value = $Matches[1] }
            elseif ($server -notmatch '[=;]') { $value = $server }
        }
    }
    if (!$value) { $value = Read-Host '请输入自己代理客户端的本地 HTTP/Mixed 地址，例如 127.0.0.1:7890' }
    $value = $value.Trim()
    if ($value -notmatch '^http://') { $value = 'http://' + $value }
    if ($value -notmatch '^http://(localhost|127\.0\.0\.1|\[::1\]):([0-9]{1,5})/?$') {
        throw '需要本机 HTTP/Mixed 代理地址，格式如 http://127.0.0.1:7890。请填写客户端显示的实际端口。'
    }
    $port = [int]$Matches[2]
    if ($port -lt 1 -or $port -gt 65535) { throw '端口应在 1 至 65535 之间。' }
    return [uri]$value
}

function Test-Listener([uri]$address) {
    $client = New-Object Net.Sockets.TcpClient
    try {
        $connection = $client.ConnectAsync($address.DnsSafeHost, $address.Port)
        return ($connection.Wait(500) -and $client.Connected)
    } catch { return $false }
    finally { $client.Dispose() }
}

function Get-DesktopApp {
    if ($ChatGPTExe) {
        $file = Get-Item -LiteralPath $ChatGPTExe
        if ($file.PSIsContainer -or $file.Extension -ne '.exe') { throw 'ChatGPTExe 应指向应用的 .exe 文件。' }
        return $file.FullName
    }
    $root = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages'
    $packages = Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue |
        Where-Object PSChildName -match '^OpenAI\.(Codex|ChatGPT-Desktop)_.*__2p2nqsd0c76g0$' |
        Sort-Object { [version]($_.PSChildName.Split('_')[1]) } -Descending
    foreach ($pkg in $packages) {
        $folder = (Get-ItemProperty -LiteralPath $pkg.PSPath).PackageRootFolder
        foreach ($relative in 'app\ChatGPT.exe','ChatGPT.exe') {
            $candidate = Join-Path $folder $relative
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
        }
    }
}

try {
    $proxy = Get-LocalProxy $ProxyUrl
    $endpoint = $proxy.GetLeftPart([UriPartial]::Authority)
    if (!(Test-Listener $proxy) -and $ProxyClient) {
        $clientFile = Get-Item -LiteralPath $ProxyClient
        if ($clientFile.Extension -ne '.exe') { throw 'ProxyClient 应指向代理客户端的 .exe 文件。' }
        if (!(Get-Process -Name $clientFile.BaseName -ErrorAction SilentlyContinue)) {
            Start-Process -FilePath $clientFile.FullName -WorkingDirectory $clientFile.DirectoryName
        }
        $deadline = [datetime]::UtcNow.AddSeconds(45)
        while (!(Test-Listener $proxy) -and [datetime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 500 }
    }
    if (!(Test-Listener $proxy)) { throw "无法连接 $endpoint。请启动代理客户端，连接节点并核对 HTTP/Mixed 端口。" }

    if ($Measure) {
        $curl = (Get-Command curl.exe -CommandType Application).Source
        # curl reads the proxy exclusion list from the environment, including on Windows.
        $env:NO_PROXY = 'localhost,127.0.0.1,::1'
        foreach ($route in 'direct','proxy') {
            $flags = if ($route -eq 'direct') { @('--noproxy','*') } else { @('--proxy',$endpoint) }
            & $curl -q @flags --head --silent --show-error --output NUL --max-time 15 --write-out "$route HTTP=%{http_code} TTFB=%{time_starttransfer}s total=%{time_total}s\n" 'https://chatgpt.com/'
            if ($LASTEXITCODE) { Write-Warning "$route 请求失败，curl 退出码 $LASTEXITCODE" }
        }
        return
    }

    $app = if (!$Web) { Get-DesktopApp }
    $env:HTTP_PROXY = $endpoint
    $env:HTTPS_PROXY = $endpoint
    $env:NO_PROXY = 'localhost,127.0.0.1,::1'
    if ($app) {
        if (Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($app)) -ErrorAction SilentlyContinue) {
            throw 'ChatGPT 已在运行。请保存工作，从托盘退出 ChatGPT 后重试，或使用网页模式。'
        }
        Start-Process -FilePath $app -ArgumentList "--proxy-server=$endpoint" -WorkingDirectory (Split-Path $app)
    } else {
        $browser = foreach ($base in @(${env:ProgramFiles(x86)},$env:ProgramFiles,$env:LOCALAPPDATA)) {
            if (!$base) { continue }
            foreach ($relative in 'Microsoft\Edge\Application\msedge.exe','Google\Chrome\Application\chrome.exe') {
                $path = Join-Path $base $relative
                if (Test-Path -LiteralPath $path -PathType Leaf) { $path }
            }
        }
        if (!$browser) { throw '找不到 ChatGPT、Edge 或 Chrome。请安装其中一个，或用 -ChatGPTExe 指定应用路径。' }
        $profile = Join-Path $env:LOCALAPPDATA ("ChatGPTProxyLauncher\" + [IO.Path]::GetFileNameWithoutExtension(@($browser)[0]) + "-" + $proxy.DnsSafeHost.Replace(':','_') + "-" + $proxy.Port)
        Start-Process -FilePath @($browser)[0] -ArgumentList @("--proxy-server=$endpoint",('--user-data-dir="{0}"' -f $profile),'--app=https://chatgpt.com/')
    }
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
