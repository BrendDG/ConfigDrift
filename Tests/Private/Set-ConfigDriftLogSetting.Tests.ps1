BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Set-ConfigDriftLogSetting' {
    BeforeEach {
        InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Set-ConfigDriftLogSetting -Path 'C:\ConfigDrift\logs\start.log' -MinimumLevel 'Info'
        }
    }

    It 'zet pad en minimumniveau' {
        $logSetting = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Set-ConfigDriftLogSetting -Path 'C:\ConfigDrift\logs\nieuw.log' -MinimumLevel 'Error'
            Get-ConfigDriftLogSetting
        }

        $logSetting.Path | Should -Be 'C:\ConfigDrift\logs\nieuw.log'
        $logSetting.MinimumLevel | Should -Be 'Error'
    }

    It 'laat het pad ongemoeid als enkel het niveau meegegeven wordt' {
        $logSetting = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Set-ConfigDriftLogSetting -MinimumLevel 'Warning'
            Get-ConfigDriftLogSetting
        }

        $logSetting.Path | Should -Be 'C:\ConfigDrift\logs\start.log'
        $logSetting.MinimumLevel | Should -Be 'Warning'
    }

    It 'weigert een onbekend niveau' {
        InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            { Set-ConfigDriftLogSetting -MinimumLevel 'Debug' } | Should -Throw
        }
    }

    It 'wijzigt niets met -WhatIf' {
        $logSetting = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Set-ConfigDriftLogSetting -Path 'C:\ConfigDrift\logs\nieuw.log' -MinimumLevel 'Error' -WhatIf
            Get-ConfigDriftLogSetting
        }

        $logSetting.Path | Should -Be 'C:\ConfigDrift\logs\start.log'
        $logSetting.MinimumLevel | Should -Be 'Info'
    }
}
