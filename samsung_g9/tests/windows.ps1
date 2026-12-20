# Run with Windows PowerShell 5.1, powershell.exe -NoProfile -File tests\windows.ps1
# Copy batch files only. No real winddcutil.exe or physical monitor is involved.
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -ne 'Desktop') {
    throw 'Use Windows PowerShell 5.1 (powershell.exe) for this test.'
}
$source = Join-Path $PSScriptRoot '..\windows'
$temp = Join-Path ([IO.Path]::GetTempPath()) ('G9 test ' + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $temp | Out-Null

# Each winddcutil invocation is a separate process. Keep each register in a file.
$mock = @'
using System;
using System.IO;

class FakeMonitor {
    static int Main(string[] args) {
        if (args[0] == "detect") {
            Console.WriteLine("1 Odyssey G95NC");
            return 0;
        }
        if (args[1] != "1") return 1;
        string code = args[2].ToLowerInvariant();
        string path = code + ".txt";
        int current = int.Parse(File.ReadAllText(path));
        if (args[0] == "getvcp") {
            Console.WriteLine("VCP {0} {1}", code, current);
            return 0;
        }
        if (args[0] != "setvcp") return 1;
        int value = args[3].StartsWith("0x") ? Convert.ToInt32(args[3], 16) : int.Parse(args[3]);
        File.AppendAllText("writes.txt", code + "=" + value + "\n");
        switch (code) {
            case "0xe2": current = (current & ~1) | value; break;
            case "0xe3":
                // E3 reads pack two sources. A write targets just one pane.
                if (value == 0x0102) current = (current & 0xff00) | 2;
                else if (value == 1) current = (current & 0xff) | 0x0100;
                else return 1;
                break;
            case "0x60": current = value; break;
            default: return 1;
        }
        File.WriteAllText(path, current.ToString());
        return 0;
    }
}
'@

function Test-G9Transition {
    param([string]$Script, [int]$Layout, [int]$Panes, [string]$ExpectedWrites, [int]$ExpectedExit = 0)
    Set-Content -Encoding Ascii -Path '0xe2.txt' -Value $Layout
    Set-Content -Encoding Ascii -Path '0xe3.txt' -Value $Panes
    Set-Content -Encoding Ascii -Path '0x60.txt' -Value 15
    Set-Content -Encoding Ascii -Path writes.txt -Value '' -NoNewline

    # NUL prevents pause prompts and skips the real hardware settling delays.
    $command = 'call ".\' + $Script + '.cmd" <nul >output.txt 2>&1'
    Set-Content -Encoding Ascii -Path run.cmd -Value @('@echo off', $command, 'exit /b %errorlevel%')
    & "$env:SystemRoot\System32\cmd.exe" /d /v:off /c .\run.cmd
    $exitCode = $LASTEXITCODE
    $writes = @(Get-Content -Path writes.txt) -join ','
    $label = '{0} E2={1:X4} E3={2:X4}' -f $Script, $Layout, $Panes
    if ($exitCode -ne $ExpectedExit -or $writes -ne $ExpectedWrites) {
        Get-Content -Path output.txt | Write-Host
        throw "$label expected exit $ExpectedExit and [$ExpectedWrites], got $exitCode and [$writes]"
    }
    Write-Host "PASS $label"
}

try {
    Copy-Item -Path (Join-Path $source '*.cmd') -Destination $temp
    Add-Type -TypeDefinition $mock -OutputAssembly (Join-Path $temp 'winddcutil.exe') -OutputType ConsoleApplication
    Push-Location -LiteralPath $temp
    try {
        Test-G9Transition 'Check G9' 0x3901 0x0102 ''
        Test-G9Transition Game 0x3901 0x0102 '0xe2=0,0x60=15'
        # The PC is on DP, so switch its pane last.
        Test-G9Transition Work 0x3900 0x1000 '0xe2=1,0xe3=258,0xe3=1'
        Test-G9Transition Work 0x3901 0x0010 '0xe3=1,0xe3=258'
        Test-G9Transition Work 0x3901 0x0110 '0xe3=258'
        Test-G9Transition Work 0x3901 0x1002 '0xe3=1'
        Test-G9Transition Work 0x3901 0x0201 '' 1
        Test-G9Transition Work 0x3903 0x1000 '' 1
        Test-G9Transition Game 0x0000 0x0102 '' 1
        Test-G9Transition Work 0x3901 0x0102 ''
    } finally {
        Pop-Location
    }
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force
}
