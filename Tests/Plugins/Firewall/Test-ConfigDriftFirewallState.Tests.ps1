BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Een antwoord van de server voor een regel.
    function New-TestAnswer {
        param([string]$Name = 'HTTP-In', [hashtable]$Field = @{})
        $answer = @{
            Key = "Firewall:$Name"; Exists = $true; Name = $Name; Enabled = 'True'
            Direction = 'Inbound'; Action = 'Allow'; Protocol = 'TCP'; LocalPort = @('80'); Error = $null
        }
        foreach ($fieldName in $Field.Keys) {
            $answer[$fieldName] = $Field[$fieldName]
        }
        [pscustomobject]$answer
    }

    function Get-TestFinding {
        param([hashtable]$Desired, [object[]]$Actual, [hashtable]$Comparison = @{})
        $testParameters = @{
            ComputerName = 'web1'
            DesiredState = @(
                if ($Desired) {
                    [pscustomobject]@{
                        Key = "Firewall:$($Desired.Name)"; Type = 'Firewall'; Id = $Desired.Name; Properties = $Desired
                    }
                }
            )
            ActualState  = @($Actual)
            Comparison   = $Comparison
        }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ TestParameters = $testParameters } -ScriptBlock {
            param($TestParameters)
            Test-ConfigDriftFirewallState @TestParameters
        }
    }

    $fullRule = @{ Name = 'HTTP-In'; LocalPort = 80; Protocol = 'TCP'; Direction = 'Inbound'; Action = 'Allow' }
}

Describe 'Test-ConfigDriftFirewallState' {
    It 'geeft Compliant als naam, poort, protocol en richting kloppen' {
        (Get-TestFinding -Desired $fullRule -Actual (New-TestAnswer)).State | Should -Be 'Compliant'
    }

    It 'geeft Drifted met de poort in Difference bij een afwijkende poort' {
        $finding = Get-TestFinding -Desired $fullRule -Actual (New-TestAnswer -Field @{ LocalPort = @('8080') })

        $finding.State | Should -Be 'Drifted'
        $finding.Severity | Should -Be 'Medium'
        $finding.Difference | Should -Be 'Poort is 8080, verwacht 80.'
    }

    It 'geeft Missing als de regel ontbreekt' {
        $finding = Get-TestFinding -Desired $fullRule -Actual (New-TestAnswer -Field @{ Exists = $false })

        $finding.State | Should -Be 'Missing'
        $finding.Severity | Should -Be 'Medium'
    }

    It 'vergelijkt enkel op naam als de configuratie enkel een naam opgeeft' {
        $field = @{ LocalPort = @('8080'); Protocol = 'UDP'; Direction = 'Outbound' }

        $finding = Get-TestFinding -Desired @{ Name = 'HTTP-In' } -Actual (New-TestAnswer -Field $field)

        $finding.State | Should -Be 'Compliant'
    }

    It 'telt een uitgeschakelde regel als afwijkend, ook met enkel een naam' {
        $disabled = New-TestAnswer -Field @{ Enabled = 'False' }

        $finding = Get-TestFinding -Desired @{ Name = 'HTTP-In' } -Actual $disabled

        $finding.State | Should -Be 'Drifted'
        $finding.Difference | Should -Be 'Ingeschakeld is False, verwacht True.'
    }

    It 'laat de gewenste toestand van de aanroeper ongemoeid' {
        $desired = @{ Name = 'HTTP-In' }

        $null = Get-TestFinding -Desired $desired -Actual (New-TestAnswer)

        $desired.ContainsKey('Enabled') | Should -BeFalse
    }

    It 'meldt in Strict een regel die niet in de configuratie staat, met ernst High' {
        $actual = @((New-TestAnswer), (New-TestAnswer -Name 'Extra-In' -Field @{ LocalPort = @('3389') }))

        $findings = @(Get-TestFinding -Desired $fullRule -Actual $actual -Comparison @{ Firewall = 'Strict' })

        $findings.State | Should -Be @('Compliant', 'Unexpected')
        $findings[1].Id | Should -Be 'Extra-In'
        $findings[1].Severity | Should -Be 'High'
    }

    It 'negeert diezelfde regel in Lenient' {
        $actual = @((New-TestAnswer), (New-TestAnswer -Name 'Extra-In'))

        $findings = @(Get-TestFinding -Desired $fullRule -Actual $actual -Comparison @{ Firewall = 'Lenient' })

        $findings | Should -HaveCount 1
    }
}
