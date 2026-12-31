BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    function Invoke-TestCorrection {
        param([string]$Id = 'HTTP-In', [object]$Desired, [bool]$Protected = $false, [switch]$WhatIf)
        $finding = [pscustomobject]@{
            Type = 'Firewall'; Id = $Id; Protected = $Protected
            DesiredValue = if ($Desired) { [pscustomobject]$Desired } else { $null }
        }
        $scopeParameters = @{ Finding = $finding; IsWhatIf = $WhatIf.IsPresent }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Finding, $IsWhatIf)
            Set-ConfigDriftFirewallState -Finding $Finding -WhatIf:$IsWhatIf
        }
    }

    $fullRule = @{
        Name = 'HTTP-In'; LocalPort = 80; Protocol = 'TCP'; Direction = 'Inbound'; Action = 'Allow'; Enabled = 'True'
    }
}

Describe 'Set-ConfigDriftFirewallState' {
    # Alle firewallcmdlets zijn nagebootst: geen enkele echte regel verandert.
    BeforeEach {
        $existingRule = [pscustomobject]@{ Name = 'HTTP-In' }
        Mock -CommandName 'Get-NetFirewallRule' -ModuleName 'ConfigDrift' -MockWith { $existingRule }
        Mock -CommandName 'New-NetFirewallRule' -ModuleName 'ConfigDrift'
        Mock -CommandName 'Set-NetFirewallRule' -ModuleName 'ConfigDrift'
        Mock -CommandName 'Disable-NetFirewallRule' -ModuleName 'ConfigDrift'
        Mock -CommandName 'Remove-NetFirewallRule' -ModuleName 'ConfigDrift'

        function Assert-NothingChanged {
            $commands = @(
                'New-NetFirewallRule', 'Set-NetFirewallRule', 'Disable-NetFirewallRule', 'Remove-NetFirewallRule'
            )
            foreach ($command in $commands) {
                Should -Invoke -CommandName $command -ModuleName 'ConfigDrift' -Times 0 -Exactly
            }
        }
    }

    Context 'beschermde regels' {
        It 'weigert een beschermde regel, met de reden in de uitvoer, en wijzigt niets' {
            $result = Invoke-TestCorrection -Desired $fullRule -Protected $true

            $result.Changed | Should -BeFalse
            $result.Error | Should -BeLike "Overgeslagen*'HTTP-In' is beschermd*"
            Assert-NothingChanged
        }

        It 'schakelt de WinRM-regel niet uit, ook niet in Strict' {
            $result = Invoke-TestCorrection -Id 'WINRM-HTTP-In-TCP' -Desired $null -Protected $true

            $result.Error | Should -BeLike '*beschermd*'
            Assert-NothingChanged
        }
    }

    It 'maakt een ontbrekende regel aan met de velden uit de configuratie' {
        Mock -CommandName 'Get-NetFirewallRule' -ModuleName 'ConfigDrift'

        $result = Invoke-TestCorrection -Desired $fullRule

        $result.Changed | Should -BeTrue
        Should -Invoke -CommandName 'New-NetFirewallRule' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'HTTP-In' -and $LocalPort -eq 80 -and $Protocol -eq 'TCP' -and
            $Direction -eq 'Inbound' -and $Action -eq 'Allow'
        }
    }

    It 'weigert een ontbrekende regel aan te maken zonder poort, want die zou alles openzetten' {
        Mock -CommandName 'Get-NetFirewallRule' -ModuleName 'ConfigDrift'

        $result = Invoke-TestCorrection -Desired @{ Name = 'HTTP-In'; Enabled = 'True' }

        $result.Error | Should -BeLike '*kan niet aangemaakt worden*Direction, Action, Protocol, LocalPort*'
        Assert-NothingChanged
    }

    It 'past een afwijkende regel aan met enkel de velden uit de configuratie' {
        $result = Invoke-TestCorrection -Desired @{ Name = 'HTTP-In'; LocalPort = 80; Enabled = 'True' }

        $result.Changed | Should -BeTrue
        Should -Invoke -CommandName 'Set-NetFirewallRule' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            $LocalPort -eq 80 -and $Enabled -eq 'True' -and -not $PesterBoundParameters.ContainsKey('Protocol')
        }
    }

    It 'schakelt een onverwachte regel uit, maar verwijdert ze niet' {
        $result = Invoke-TestCorrection -Id 'Extra-In' -Desired $null

        $result.Changed | Should -BeTrue
        Should -Invoke -CommandName 'Disable-NetFirewallRule' -ModuleName 'ConfigDrift' -Times 1 -Exactly
        Should -Invoke -CommandName 'Remove-NetFirewallRule' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        $result.NewValue.Enabled | Should -Be 'False'
    }

    It 'wijzigt niets met -WhatIf, in <Case>' -ForEach @(
        @{ Case = 'een ontbrekende regel'; Exists = $false; Id = 'HTTP-In'; WithDesired = $true }
        @{ Case = 'een afwijkende regel'; Exists = $true; Id = 'HTTP-In'; WithDesired = $true }
        @{ Case = 'een onverwachte regel'; Exists = $true; Id = 'Extra-In'; WithDesired = $false }
    ) {
        if (-not $Exists) {
            Mock -CommandName 'Get-NetFirewallRule' -ModuleName 'ConfigDrift'
        }
        $desired = if ($WithDesired) { $fullRule } else { $null }

        $result = Invoke-TestCorrection -Id $Id -Desired $desired -WhatIf

        $result.Changed | Should -BeFalse
        Assert-NothingChanged
    }

    It 'geeft een mislukte correctie terug als data' {
        Mock -CommandName 'Set-NetFirewallRule' -ModuleName 'ConfigDrift' -MockWith { throw 'Toegang geweigerd' }

        $result = Invoke-TestCorrection -Desired $fullRule

        $result.Changed | Should -BeFalse
        $result.Error | Should -Be 'Toegang geweigerd'
    }
}
