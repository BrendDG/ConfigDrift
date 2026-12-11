BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    function Invoke-TestCorrection {
        param([hashtable]$Desired = @{}, [switch]$WhatIf)

        $desiredValue = @{
            Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Environment'; Value = 'Prod'; ValueType = 'String'
        }
        foreach ($field in $Desired.Keys) {
            $desiredValue[$field] = $Desired[$field]
        }
        $finding = [pscustomobject]@{
            Type = 'Registry'; Id = 'Sleutel'; DesiredValue = [pscustomobject]$desiredValue
        }
        $scopeParameters = @{ Finding = $finding; IsWhatIf = $WhatIf.IsPresent }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Finding, $IsWhatIf)
            Set-ConfigDriftRegistryState -Finding $Finding -WhatIf:$IsWhatIf
        }
    }
}

Describe 'Set-ConfigDriftRegistryState' {
    # New-Item en New-ItemProperty zijn nagebootst: deze tests raken het echte register nooit.
    BeforeEach {
        Mock -CommandName 'Test-Path' -ModuleName 'ConfigDrift' -MockWith { $true }
        Mock -CommandName 'New-Item' -ModuleName 'ConfigDrift'
        Mock -CommandName 'New-ItemProperty' -ModuleName 'ConfigDrift'
    }

    It 'schrijft de waarde weg met het type uit de configuratie' {
        $result = Invoke-TestCorrection -Desired @{ Value = 1; ValueType = 'DWord' }

        $result.Changed | Should -BeTrue
        $result.Error | Should -BeNullOrEmpty
        $invokeParameters = @{
            CommandName     = 'New-ItemProperty'
            ModuleName      = 'ConfigDrift'
            Times           = 1
            Exactly         = $true
            ParameterFilter = {
                $LiteralPath -eq 'HKLM:\SOFTWARE\Contoso' -and $Name -eq 'Environment' -and
                $Value -eq 1 -and $PropertyType -eq 'DWord'
            }
        }
        Should -Invoke @invokeParameters
    }

    It 'maakt een bestaande sleutel nooit opnieuw aan, want dat zou alle waarden wissen' {
        $null = Invoke-TestCorrection

        Should -Invoke -CommandName 'New-Item' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'maakt de sleutel aan als die nog niet bestaat' {
        Mock -CommandName 'Test-Path' -ModuleName 'ConfigDrift' -MockWith { $false }

        $result = Invoke-TestCorrection

        $result.Changed | Should -BeTrue
        Should -Invoke -CommandName 'New-Item' -ModuleName 'ConfigDrift' -Times 1 -Exactly
        Should -Invoke -CommandName 'New-ItemProperty' -ModuleName 'ConfigDrift' -Times 1 -Exactly
    }

    It 'wijzigt niets met -WhatIf, ook niet als de sleutel ontbreekt' {
        Mock -CommandName 'Test-Path' -ModuleName 'ConfigDrift' -MockWith { $false }

        $result = Invoke-TestCorrection -WhatIf

        $result.Changed | Should -BeFalse
        Should -Invoke -CommandName 'New-Item' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        Should -Invoke -CommandName 'New-ItemProperty' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'geeft een mislukte correctie terug als data' {
        Mock -CommandName 'New-ItemProperty' -ModuleName 'ConfigDrift' -MockWith { throw 'Toegang geweigerd' }

        $result = Invoke-TestCorrection

        $result.Changed | Should -BeFalse
        $result.Error | Should -Be 'Toegang geweigerd'
    }

    It 'weigert een pad buiten HKLM' {
        $result = Invoke-TestCorrection -Desired @{ Path = 'HKCU:\SOFTWARE\Contoso' }

        $result.Error | Should -BeLike '*niet onder HKLM*'
        Should -Invoke -CommandName 'New-ItemProperty' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'weigert een instelling zonder waarde' {
        $result = Invoke-TestCorrection -Desired @{ Value = $null }

        $result.Error | Should -BeLike '*geen Value*'
    }
}
