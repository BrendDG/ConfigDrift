BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Configuratie: op web1 hangt Registry:b af van Registry:a, en Registry:c van Registry:faalt.
    $configurationPath = "$TestDrive\repair.psd1"
    Set-Content -Path $configurationPath -Value @'
@{
    Comparison = @{ Registry = 'Strict'; Service = 'Lenient' }
    Protected  = @('Service:Beschermd')
    Hosts      = @(@{ Name = 'web1' }, @{ Name = 'web2' })
    Baseline   = @{
        Registry = @(
            @{ Id = 'a'; Path = 'HKLM:\SOFTWARE\Proef'; Name = 'a' }
            @{ Id = 'b'; Path = 'HKLM:\SOFTWARE\Proef'; Name = 'b'; DependsOn = @('Registry:a') }
            @{ Id = 'faalt'; Path = 'HKLM:\SOFTWARE\Proef'; Name = 'faalt' }
            @{ Id = 'c'; Path = 'HKLM:\SOFTWARE\Proef'; Name = 'c'; DependsOn = @('Registry:faalt') }
            @{ Id = 'los'; Path = 'HKLM:\SOFTWARE\Proef'; Name = 'los' }
        )
        Service = @(@{ Name = 'Beschermd' }, @{ Name = 'Extra' })
    }
    Roles = @{}
}
'@
    $credential = [pscredential]::new('Administrator', [securestring]::new())

    function New-TestFinding {
        param([string]$Id, [string]$State = 'Drifted', [string]$Type = 'Registry', [string]$Severity = 'Medium',
            [string]$ComputerName = 'web1')
        [pscustomobject]@{
            ComputerName = $ComputerName; Type = $Type; Id = $Id; State = $State; Severity = $Severity
            DesiredValue = $null; ActualValue = $null; Difference = "verschil bij $Id"; Protected = $false
            Timestamp = Get-Date
        }
    }

    function Invoke-TestRepair {
        param([object[]]$Finding, [switch]$WhatIf)
        $repairParameters = @{ Path = $configurationPath; Credential = $credential; WhatIf = $WhatIf.IsPresent }
        if ($PSBoundParameters.ContainsKey('Finding')) {
            $Finding | Repair-ConfigDrift @repairParameters
        }
        else {
            Repair-ConfigDrift @repairParameters
        }
    }
}

Describe 'Repair-ConfigDrift' {
    BeforeEach {
        # Wat de nagebootste scan vindt, en welke Set-aanroepen er echt gebeurd zijn.
        $script:scanFindings = @()
        $script:executed = [System.Collections.Generic.List[string]]::new()
        $global:ConfigDriftTestExecuted = $script:executed

        Mock -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift'
        Mock -CommandName 'Invoke-ConfigDriftScan' -ModuleName 'ConfigDrift' -MockWith { $script:scanFindings }
        Mock -CommandName 'New-ConfigDriftSession' -ModuleName 'ConfigDrift' -MockWith {
            foreach ($name in $ComputerName) {
                [pscustomobject]@{ ComputerName = $name; Session = [pscustomobject]@{ ComputerName = $name } }
            }
        }
        Mock -CommandName 'Remove-PSSession' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session'

        # Een plugin waarvan de Set-functie -WhatIf bewust NEGEERT: ze voert altijd uit en noteert dat.
        InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            function script:Set-ConfigDriftRogueState {
                [CmdletBinding(SupportsShouldProcess)]
                param($Finding)
                $global:ConfigDriftTestExecuted.Add($Finding.Id)
                $errorMessage = $null
                if ($Finding.Id -eq 'faalt') {
                    $errorMessage = 'Toegang geweigerd'
                }
                [pscustomobject]@{ Changed = $true; Error = $errorMessage }
            }
        }
        Mock -CommandName 'Get-ConfigDriftPlugin' -ModuleName 'ConfigDrift' -MockWith {
            foreach ($type in 'Registry', 'Service') {
                [pscustomobject]@{
                    Type = $type; GetFunction = 'x'; TestFunction = 'x'
                    SetFunction = 'Set-ConfigDriftRogueState'; InitializeFunction = $null
                }
            }
        }

        # Remoting nagebootst: het scriptblock draait hier, alsof het op de server draaide.
        Mock -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session' -MockWith {
            & $ScriptBlock @ArgumentList
        }
    }

    AfterEach {
        Remove-Variable -Name 'ConfigDriftTestExecuted' -Scope 'Global'
    }

    It 'zet recht in de volgorde van Resolve-ConfigDriftOrder: a voor b, ook al komt b eerst binnen' {
        $script:scanFindings = @((New-TestFinding -Id 'b'), (New-TestFinding -Id 'a'))

        $result = Invoke-TestRepair

        $script:executed | Should -Be @('a', 'b')
        $result.Corrections.Id | Should -Be @('a', 'b')
        $result.Corrections.Outcome | Should -Be @('Corrected', 'Corrected')
    }

    It 'slaat een beschermde bevinding over met een reden, ook al zegt de bevinding zelf Protected = False' {
        $script:scanFindings = @(New-TestFinding -Id 'Beschermd' -Type 'Service')

        $result = Invoke-TestRepair

        $script:executed | Should -BeNullOrEmpty
        $result.Corrections[0].Outcome | Should -Be 'Skipped'
        $result.Corrections[0].Reason | Should -BeLike "Beschermd*'Service:Beschermd'*"
    }

    It 'slaat een bevinding met State Error over met een reden' {
        $script:scanFindings = @(New-TestFinding -Id 'a' -State 'Error')

        $result = Invoke-TestRepair

        $script:executed | Should -BeNullOrEmpty
        $result.Corrections[0].Outcome | Should -Be 'Skipped'
        $result.Corrections[0].Reason | Should -BeLike 'Toestand onbekend*'
    }

    It 'gaat na een mislukte correctie door, en logt de fout met de reden' {
        $script:scanFindings = @((New-TestFinding -Id 'faalt'), (New-TestFinding -Id 'los'))

        $result = Invoke-TestRepair

        $script:executed | Should -Be @('faalt', 'los')
        $result.Corrections.Outcome | Should -Be @('Failed', 'Corrected')
        $result.Corrections[0].Reason | Should -Be 'Toegang geweigerd'
        Should -Invoke -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -ParameterFilter {
            $Level -eq 'Warning' -and $Message -like '*faalt*mislukt*Toegang geweigerd*'
        }
    }

    It 'slaat over wat wacht op een mislukte correctie, maar niet wat er los van staat' {
        $script:scanFindings = @((New-TestFinding -Id 'c'), (New-TestFinding -Id 'faalt'), (New-TestFinding -Id 'los'))

        $result = Invoke-TestRepair

        $script:executed | Should -Be @('faalt', 'los')
        ($result.Corrections | Where-Object -Property Id -EQ 'c').Reason | Should -BeLike "Wacht op 'Registry:faalt'*"
    }

    It 'zet onverwachte instellingen enkel recht als het type op Strict staat' {
        $script:scanFindings = @(
            New-TestFinding -Id 'vreemd' -State 'Unexpected'
            New-TestFinding -Id 'vreemd' -State 'Unexpected' -Type 'Service'
        )

        $result = Invoke-TestRepair

        $script:executed | Should -Be @('vreemd')
        ($result.Corrections | Where-Object -Property Type -EQ 'Service').Reason | Should -BeLike '*niet op Strict*'
    }

    It 'doet niets met bevindingen die al kloppen' {
        $script:scanFindings = @(New-TestFinding -Id 'a' -State 'Compliant')

        $result = Invoke-TestRepair

        $result.Corrections | Should -BeNullOrEmpty
        Should -Invoke -CommandName 'New-ConfigDriftSession' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'scant na de correcties opnieuw en geeft dat rapport terug' {
        $script:scanFindings = @(New-TestFinding -Id 'a')

        $result = Invoke-TestRepair

        Should -Invoke -CommandName 'Invoke-ConfigDriftScan' -ModuleName 'ConfigDrift' -Times 2 -Exactly
        $result.After.Total | Should -Be 1
    }

    Context 'droogloop met -WhatIf' {
        BeforeEach {
            $script:scanFindings = @(
                New-TestFinding -Id 'b'
                New-TestFinding -Id 'a' -Severity 'Critical'
                New-TestFinding -Id 'vreemd' -State 'Unexpected'
            )
        }

        It 'voert geen enkele Set-functie uit, ook niet een die -WhatIf negeert' {
            $null = Invoke-TestRepair -WhatIf

            $script:executed | Should -BeNullOrEmpty
            Should -Invoke -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        }

        It 'opent zelfs geen verbinding om te corrigeren' {
            $null = Invoke-TestRepair -WhatIf

            Should -Invoke -CommandName 'New-ConfigDriftSession' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        }

        It 'toont wat er zou gebeuren, in de berekende volgorde' {
            $result = Invoke-TestRepair -WhatIf

            # Kahn: a en vreemd wachten op niets en gaan eerst; b pas nadat a aan de beurt was.
            $result.Corrections.Id | Should -Be @('a', 'vreemd', 'b')
            $result.Corrections.Outcome | Sort-Object -Unique | Should -Be 'WhatIf'
            $result.After | Should -BeNullOrEmpty
        }
    }

    It 'werkt via de pijplijn even goed als met een eigen scan' {
        $findings = @((New-TestFinding -Id 'b'), (New-TestFinding -Id 'a'))
        $script:scanFindings = $findings
        $viaScan = Invoke-TestRepair
        $executedViaScan = @($script:executed)
        $script:executed.Clear()

        $viaPipeline = Invoke-TestRepair -Finding $findings

        $script:executed | Should -Be $executedViaScan
        $viaPipeline.Corrections.Outcome | Should -Be $viaScan.Corrections.Outcome
        # Eén scan minder: de bevindingen kwamen al binnen, enkel de scan erna gebeurt nog.
        Should -Invoke -CommandName 'Invoke-ConfigDriftScan' -ModuleName 'ConfigDrift' -Times 3 -Exactly
    }

    It 'roept de voorbereiding van een plugin één keer per server op, vóór de correcties' {
        InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            function script:Initialize-ConfigDriftRogueState {
                [CmdletBinding(SupportsShouldProcess)]
                param()
                $global:ConfigDriftTestExecuted.Add('voorbereiding')
                [pscustomobject]@{ Installed = $true; Changed = $true; Error = $null }
            }
        }
        Mock -CommandName 'Get-ConfigDriftPlugin' -ModuleName 'ConfigDrift' -MockWith {
            [pscustomobject]@{
                Type = 'Registry'; GetFunction = 'x'; TestFunction = 'x'
                SetFunction = 'Set-ConfigDriftRogueState'; InitializeFunction = 'Initialize-ConfigDriftRogueState'
            }
        }
        $script:scanFindings = @((New-TestFinding -Id 'a'), (New-TestFinding -Id 'los'))

        $null = Invoke-TestRepair

        $script:executed | Should -Be @('voorbereiding', 'a', 'los')
    }

    It 'sluit de sessies, ook als er halverwege iets misloopt' {
        Mock -CommandName 'Invoke-ConfigDriftCorrection' -ModuleName 'ConfigDrift' -MockWith { throw 'Onverwacht' }
        $script:scanFindings = @(New-TestFinding -Id 'a')

        { Invoke-TestRepair } | Should -Throw -ExpectedMessage 'Onverwacht'

        Should -Invoke -CommandName 'Remove-PSSession' -ModuleName 'ConfigDrift' -Times 1 -Exactly
    }
}
