BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    function Test-TestProtected {
        param([string]$Type, [string]$Id, [string[]]$ProtectedKey = @())
        $scopeParameters = @{
            Finding      = [pscustomobject]@{ Type = $Type; Id = $Id }
            ProtectedKey = $ProtectedKey
        }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Finding, $ProtectedKey)
            Test-ConfigDriftProtected -Finding $Finding -ProtectedKey $ProtectedKey
        }
    }
}

Describe 'Test-ConfigDriftProtected' {
    It 'beschermt wat in de beschermde lijst staat' {
        Test-TestProtected -Type 'Service' -Id 'WinRM' -ProtectedKey 'Service:WinRM' | Should -BeTrue
    }

    It 'beschermt niet wat niet in de lijst staat' {
        Test-TestProtected -Type 'Service' -Id 'W32Time' -ProtectedKey 'Service:WinRM' | Should -BeFalse
    }

    It 'let niet op hoofdletters' {
        Test-TestProtected -Type 'service' -Id 'winrm' -ProtectedKey 'Service:WinRM' | Should -BeTrue
    }

    It 'beschermt een registersleutel met dubbele punten in de Id' {
        $key = 'Registry:HKLM:\SOFTWARE\Contoso\Environment'
        Test-TestProtected -Type 'Registry' -Id 'HKLM:\SOFTWARE\Contoso\Environment' -ProtectedKey $key |
            Should -BeTrue
    }

    It 'beschermt een gelijkaardige sleutel niet' {
        Test-TestProtected -Type 'Firewall' -Id 'HTTP-In-Extra' -ProtectedKey 'Firewall:HTTP-In' | Should -BeFalse
    }

    It 'beschermt de WinRM-regel <_> altijd, ook met een lege beschermde lijst' -ForEach @(
        'WINRM-HTTP-In-TCP', 'WINRM-HTTP-In-TCP-PUBLIC', 'WINRM-HTTP-In-TCP-NoScope',
        'WINRM-HTTP-Compat-In-TCP', 'winrm-http-in-tcp'
    ) {
        Test-TestProtected -Type 'Firewall' -Id $_ | Should -BeTrue
        Test-TestProtected -Type 'Firewall' -Id $_ -ProtectedKey $null | Should -BeTrue
    }

    It 'beschermt een andere regel niet zomaar' {
        Test-TestProtected -Type 'Firewall' -Id 'HTTP-In' | Should -BeFalse
    }
}
