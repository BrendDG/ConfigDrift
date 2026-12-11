BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Vraagt de toestand op van de waarde Environment in elk van de opgegeven paden.
    function Get-TestRegistryState {
        param([string[]]$Path = 'HKLM:\SOFTWARE\Contoso', [string]$Name = 'Environment')

        $settings = foreach ($singlePath in $Path) {
            [pscustomobject]@{
                Key        = "Registry:$singlePath\$Name"
                Properties = @{ Path = $singlePath; Name = $Name }
            }
        }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ Settings = @($settings) } -ScriptBlock {
            param($Settings)
            Get-ConfigDriftRegistryState -DesiredState $Settings
        }
    }
}

Describe 'Get-ConfigDriftRegistryState' {
    BeforeEach {
        # Een nagebootste registersleutel met één waarde: Environment = Prod.
        Mock -CommandName 'Test-Path' -ModuleName 'ConfigDrift' -MockWith { $true }
        Mock -CommandName 'Get-Item' -ModuleName 'ConfigDrift' -MockWith {
            $fakeKey = [pscustomobject]@{}
            $fakeKey | Add-Member -MemberType ScriptMethod -Name 'GetValueNames' -Value { @('Environment') }
            $fakeKey | Add-Member -MemberType ScriptMethod -Name 'GetValue' -Value { 'Prod' }
            $fakeKey | Add-Member -MemberType ScriptMethod -Name 'GetValueKind' -Value { 'String' }
            $fakeKey
        }
    }

    It 'leest een bestaande waarde met haar type' {
        $state = Get-TestRegistryState

        $state.Key | Should -Be 'Registry:HKLM:\SOFTWARE\Contoso\Environment'
        $state.Exists | Should -BeTrue
        $state.Value | Should -Be 'Prod'
        $state.ValueType | Should -Be 'String'
        $state.Error | Should -BeNullOrEmpty
    }

    It 'meldt dat de waarde niet bestaat als ze ontbreekt in de sleutel' {
        $state = Get-TestRegistryState -Name 'Onbestaand'

        $state.Exists | Should -BeFalse
        $state.Error | Should -BeNullOrEmpty
    }

    It 'meldt dat de waarde niet bestaat als de hele sleutel ontbreekt' {
        Mock -CommandName 'Test-Path' -ModuleName 'ConfigDrift' -MockWith { $false }

        $state = Get-TestRegistryState

        $state.Exists | Should -BeFalse
        $state.Error | Should -BeNullOrEmpty
    }

    It 'geeft een leesfout terug als data en gaat verder met de volgende instelling' {
        $mockParameters = @{
            CommandName     = 'Get-Item'
            ModuleName      = 'ConfigDrift'
            MockWith        = { throw 'Toegang geweigerd' }
            ParameterFilter = { $LiteralPath -eq 'HKLM:\SOFTWARE\Dicht' }
        }
        Mock @mockParameters

        $states = Get-TestRegistryState -Path 'HKLM:\SOFTWARE\Dicht', 'HKLM:\SOFTWARE\Contoso'

        $states[0].Exists | Should -BeFalse
        $states[0].Error | Should -Be 'Toegang geweigerd'
        $states[1].Value | Should -Be 'Prod'
    }

    It 'weigert <_>, want enkel HKLM is toegelaten' -ForEach 'HKCU:\SOFTWARE\Contoso', 'C:\Windows' {
        $state = Get-TestRegistryState -Path $_

        $state.Error | Should -BeLike '*niet onder HKLM*'
        Should -Invoke -CommandName 'Get-Item' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'geeft niets terug als er niets gevraagd wordt' {
        Get-TestRegistryState -Path @() | Should -BeNullOrEmpty
    }
}
