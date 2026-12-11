# De modus Strict van de registerplugin: wat staat er nog in dezelfde registersleutel?
BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Een gewenste registerwaarde onder HKLM:\SOFTWARE\Contoso.
    function New-TestSetting {
        param(
            [string]$Name,
            [string]$Key = "Registry:HKLM:\SOFTWARE\Contoso\$Name",
            [string]$Path = 'HKLM:\SOFTWARE\Contoso'
        )
        [pscustomobject]@{ Key = $Key; Properties = @{ Path = $Path; Name = $Name; Value = 'Prod' } }
    }

    function Get-TestState {
        param([object[]]$Setting, [bool]$IncludeUnexpected = $true)
        $scopeParameters = @{ Setting = $Setting; IncludeUnexpected = $IncludeUnexpected }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Setting, $IncludeUnexpected)
            Get-ConfigDriftRegistryState -DesiredState $Setting -IncludeUnexpected $IncludeUnexpected
        }
    }
}

Describe 'Registerplugin in modus Strict' {
    BeforeEach {
        # Een nagebootste sleutel met drie waarden, waarvan de lege naam de standaardwaarde is.
        Mock -CommandName 'Test-Path' -ModuleName 'ConfigDrift' -MockWith { $true }
        Mock -CommandName 'Get-Item' -ModuleName 'ConfigDrift' -MockWith {
            $fakeKey = [pscustomobject]@{}
            $fakeKey | Add-Member -MemberType ScriptMethod -Name 'GetValueNames' -Value { 'Environment', 'Extra', '' }
            $fakeKey | Add-Member -MemberType ScriptMethod -Name 'GetValue' -Value { 'Prod' }
            $fakeKey | Add-Member -MemberType ScriptMethod -Name 'GetValueKind' -Value { 'String' }
            $fakeKey
        }
    }

    It 'leest zonder IncludeUnexpected enkel wat gevraagd is' {
        $states = @(Get-TestState -Setting (New-TestSetting -Name 'Environment') -IncludeUnexpected $false)

        $states | Should -HaveCount 1
    }

    It 'leest met IncludeUnexpected ook de andere waarden in dezelfde sleutel' {
        $states = @(Get-TestState -Setting (New-TestSetting -Name 'Environment'))

        $states.Name | Should -Be @('Environment', 'Extra', '(Default)')
        $states[1].Key | Should -Be 'Registry:HKLM:\SOFTWARE\Contoso\Extra'
        $states[1].Value | Should -Be 'Prod'
    }

    It 'meldt elke extra waarde maar één keer als er meerdere waarden uit die sleutel gevraagd zijn' {
        $settings = @(
            New-TestSetting -Name 'Environment'
            New-TestSetting -Name '(default)' -Path 'HKLM:\software\contoso\'
        )

        $states = @(Get-TestState -Setting $settings)

        $states.Name | Should -Be @('Environment', '(default)', 'Extra')
    }

    It 'meldt een waarde met een eigen Id niet nog eens als onverwacht' {
        $setting = New-TestSetting -Name 'Environment' -Key 'Registry:eigen-id'

        $states = @(Get-TestState -Setting $setting)

        $states.Name | Should -Be @('Environment', 'Extra', '(Default)')
    }

    It 'geeft bij een onleesbare sleutel één fout, bij de gevraagde waarde' {
        Mock -CommandName 'Get-Item' -ModuleName 'ConfigDrift' -MockWith { throw 'Toegang geweigerd' }

        $states = @(Get-TestState -Setting (New-TestSetting -Name 'Environment'))

        $states | Should -HaveCount 1
        $states[0].Error | Should -Be 'Toegang geweigerd'
    }

    It 'wordt van begin tot einde <Expected> bij <Mode>' -ForEach @(
        @{ Mode = 'Lenient'; Expected = @('Compliant') }
        @{ Mode = 'Strict'; Expected = @('Compliant', 'Unexpected', 'Unexpected') }
    ) {
        $setting = New-TestSetting -Name 'Environment'
        $testParameters = @{
            ComputerName = 'web1'
            DesiredState = @($setting)
            ActualState  = @(Get-TestState -Setting $setting)
            Comparison   = @{ Registry = $Mode }
        }

        $scopeParameters = @{ TestParameters = $testParameters }
        $findings = InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($TestParameters)
            Test-ConfigDriftRegistryState @TestParameters
        }

        @($findings).State | Should -Be $Expected
    }
}
