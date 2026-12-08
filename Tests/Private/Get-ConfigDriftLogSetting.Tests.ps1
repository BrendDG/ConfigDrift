BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Get-ConfigDriftLogSetting' {
    It 'geeft standaardwaarden terug als er nog niets ingesteld is' {
        # Opnieuw importeren wist de modulevariabelen, dus er is zeker niets ingesteld.
        Import-Module -Name $modulePath -Force

        $logSetting = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Get-ConfigDriftLogSetting
        }

        $logSetting.MinimumLevel | Should -Be 'Info'
        $logSetting.Path | Should -BeLike '*ConfigDrift*configdrift.log'
    }

    It 'geeft een kopie terug die de instelling niet wijzigt' {
        $currentPath = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            $copy = Get-ConfigDriftLogSetting
            $copy.Path = 'C:\ergens\anders.log'
            (Get-ConfigDriftLogSetting).Path
        }

        $currentPath | Should -Not -Be 'C:\ergens\anders.log'
    }
}
