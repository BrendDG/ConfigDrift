BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    $location64 = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
    $location32 = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'

    function Get-TestSoftwareState {
        param([hashtable[]]$Package, [bool]$IncludeUnexpected = $false)
        $settings = foreach ($singlePackage in $Package) {
            [pscustomobject]@{ Key = "Software:$($singlePackage.Name)"; Properties = $singlePackage }
        }
        $scopeParameters = @{ Settings = @($settings); IncludeUnexpected = $IncludeUnexpected }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Settings, $IncludeUnexpected)
            Get-ConfigDriftSoftwareState -DesiredState $Settings -IncludeUnexpected $IncludeUnexpected
        }
    }

    $sevenZip = @{ Name = '7zip'; RegistryName = '7-Zip*' }
}

Describe 'Get-ConfigDriftSoftwareState' {
    BeforeEach {
        # Nagebootst register, met de echte namen uit de spike op web1. Notepad++ staat in de
        # 32-bit locatie; de update en het verborgen onderdeel tellen niet als software.
        $script:registry = @{
            $location64 = @(
                [pscustomobject]@{ DisplayName = '7-Zip 26.06 (x64)'; DisplayVersion = '26.06' }
                [pscustomobject]@{ DisplayName = 'Update voor Windows'; ParentKeyName = 'Windows' }
                [pscustomobject]@{ DisplayName = 'Verborgen onderdeel'; SystemComponent = 1 }
            )
            $location32 = @(
                [pscustomobject]@{ DisplayName = 'Notepad++ (32-bit x86)'; DisplayVersion = '8.6' }
            )
        }
        Mock -CommandName 'Get-ItemProperty' -ModuleName 'ConfigDrift' -MockWith {
            $location = $Path[0] -replace '\\\*$'
            $entries = $script:registry[$location]
            if ($entries -is [string]) {
                throw $entries
            }
            $entries
        }

        # Nagebootste boekhouding van Chocolatey: enkel 7zip, in versie 26.6.0.
        $script:nuspecs = @{ '7zip' = '<package><metadata><id>7zip</id><version>26.6.0</version></metadata></package>' }
        Mock -CommandName 'Test-Path' -ModuleName 'ConfigDrift' -MockWith {
            if ($LiteralPath -like '*.nuspec') {
                return $script:nuspecs.ContainsKey((Split-Path -Path $LiteralPath -LeafBase))
            }
            $true
        }
        Mock -CommandName 'Get-Content' -ModuleName 'ConfigDrift' -MockWith {
            $script:nuspecs[(Split-Path -Path $LiteralPath -LeafBase)]
        }
    }

    It 'vindt een pakket via het patroon uit de configuratie, met de versie van Chocolatey' {
        $state = Get-TestSoftwareState -Package $sevenZip

        $state.Key | Should -Be 'Software:7zip'
        $state.Exists | Should -BeTrue
        $state.DisplayName | Should -Be '7-Zip 26.06 (x64)'
        $state.Version | Should -Be '26.6.0'
        $state.Error | Should -BeNullOrEmpty
    }

    It 'vindt ook software in de 32-bit locatie, met versie onbekend als Chocolatey ze niet beheert' {
        $state = Get-TestSoftwareState -Package @{ Name = 'notepadplusplus'; RegistryName = 'Notepad++*' }

        $state.Exists | Should -BeTrue
        $state.Version | Should -Be 'onbekend'
        # Voor het log: zo is bij een correctie toch geweten welke versie er stond.
        $state.RegistryVersion | Should -Be '8.6'
    }

    It 'meldt een pakket dat niet in het register staat als onbestaand' {
        $state = Get-TestSoftwareState -Package @{ Name = 'git'; RegistryName = 'Git' }

        $state.Exists | Should -BeFalse
        $state.Error | Should -BeNullOrEmpty
    }

    It 'gokt niet: zonder RegistryName volgt een fout' {
        $state = Get-TestSoftwareState -Package @{ Name = '7zip' }

        $state.Exists | Should -BeFalse
        $state.Error | Should -BeLike '*geen RegistryName*'
    }

    Context 'een leesfout op een van de twee locaties' {
        BeforeEach {
            $script:registry[$location32] = 'Toegang geweigerd'
        }

        It 'vindt nog altijd wat in de andere locatie staat' {
            (Get-TestSoftwareState -Package $sevenZip).Exists | Should -BeTrue
        }

        It 'geeft Error in plaats van onbestaand, want het pakket kan in de onleesbare locatie staan' {
            $state = Get-TestSoftwareState -Package @{ Name = 'git'; RegistryName = 'Git' }

            $state.Exists | Should -BeFalse
            $state.Error | Should -BeLike '*WOW6432Node*Toegang geweigerd*'
        }
    }

    It 'geeft met IncludeUnexpected ook met de hand geïnstalleerde software, zonder updates of onderdelen' {
        $states = @(Get-TestSoftwareState -Package $sevenZip -IncludeUnexpected $true)

        $states.Key | Should -Be @('Software:7zip', 'Software:Notepad++ (32-bit x86)')
        $states[1].Version | Should -Be '8.6'
    }

    It 'geeft zonder IncludeUnexpected enkel wat gevraagd is' {
        @(Get-TestSoftwareState -Package $sevenZip) | Should -HaveCount 1
    }
}
