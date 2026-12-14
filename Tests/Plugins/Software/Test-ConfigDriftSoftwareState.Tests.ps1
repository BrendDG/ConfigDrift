BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    function New-TestAnswer {
        param([string]$Name = '7zip', [hashtable]$Field = @{})
        $answer = @{
            Key = "Software:$Name"; Exists = $true; Name = $Name
            DisplayName = '7-Zip 26.06 (x64)'; Version = '26.6.0'; Error = $null
        }
        foreach ($fieldName in $Field.Keys) {
            $answer[$fieldName] = $Field[$fieldName]
        }
        [pscustomobject]$answer
    }

    function Get-TestFinding {
        param([hashtable]$Desired, [object[]]$Actual, [hashtable]$Comparison = @{})
        $setting = [pscustomobject]@{
            Key = "Software:$($Desired.Name)"; Type = 'Software'; Id = $Desired.Name; Properties = $Desired
        }
        $testParameters = @{
            ComputerName = 'web1'; DesiredState = @($setting); ActualState = @($Actual); Comparison = $Comparison
        }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ TestParameters = $testParameters } -ScriptBlock {
            param($TestParameters)
            Test-ConfigDriftSoftwareState @TestParameters
        }
    }

    $sevenZip = @{ Name = '7zip'; RegistryName = '7-Zip*'; Version = '26.6.0' }
}

Describe 'Test-ConfigDriftSoftwareState' {
    It 'geeft Compliant als het pakket aanwezig is in de juiste versie' {
        (Get-TestFinding -Desired $sevenZip -Actual (New-TestAnswer)).State | Should -Be 'Compliant'
    }

    It 'geeft Missing met ernst Medium als het pakket ontbreekt' {
        $finding = Get-TestFinding -Desired $sevenZip -Actual (New-TestAnswer -Field @{ Exists = $false })

        $finding.State | Should -Be 'Missing'
        $finding.Severity | Should -Be 'Medium'
    }

    It 'geeft Drifted bij een afwijkende versie' {
        $finding = Get-TestFinding -Desired $sevenZip -Actual (New-TestAnswer -Field @{ Version = '25.1.0' })

        $finding.State | Should -Be 'Drifted'
        $finding.Severity | Should -Be 'Low'
        $finding.Difference | Should -Be 'Versie is 25.1.0, verwacht 26.6.0.'
    }

    It 'geeft Drifted als de versie gevraagd is maar Chocolatey het pakket niet beheert' {
        $finding = Get-TestFinding -Desired $sevenZip -Actual (New-TestAnswer -Field @{ Version = 'onbekend' })

        $finding.Difference | Should -Be 'Versie is onbekend, verwacht 26.6.0.'
    }

    It 'vergelijkt geen versie als de configuratie er geen opgeeft' {
        $desired = @{ Name = '7zip'; RegistryName = '7-Zip*' }

        (Get-TestFinding -Desired $desired -Actual (New-TestAnswer -Field @{ Version = 'onbekend' })).State |
            Should -Be 'Compliant'
    }

    It 'meldt in Strict een met de hand geïnstalleerd pakket als Unexpected, met ernst Low' {
        $manual = New-TestAnswer -Name 'Notepad++ (32-bit x86)' -Field @{ Version = '8.6' }

        $findings = @(Get-TestFinding -Desired $sevenZip -Actual (New-TestAnswer), $manual -Comparison @{
            Software = 'Strict'
        })

        $findings.State | Should -Be @('Compliant', 'Unexpected')
        $findings[1].Id | Should -Be 'Notepad++ (32-bit x86)'
        $findings[1].Severity | Should -Be 'Low'
    }

    It 'negeert datzelfde pakket in Lenient' {
        $manual = New-TestAnswer -Name 'Notepad++ (32-bit x86)'

        @(Get-TestFinding -Desired $sevenZip -Actual (New-TestAnswer), $manual) | Should -HaveCount 1
    }
}
