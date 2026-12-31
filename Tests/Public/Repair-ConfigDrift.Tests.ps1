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
        # Momentopnamen van deze tests horen niet in de echte map.
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ LogPath = "$TestDrive\logs\test.log" } -ScriptBlock {
            param($LogPath)
            Set-ConfigDriftLogSetting -Path $LogPath
        }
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
            $Level -eq 'Warning' -and $Message -like 'Correctie mislukt*faalt*Toegang geweigerd*'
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

    Context 'de vorige waarde' {
        BeforeEach {
            # Hier geen nagebootst log: de regels gaan naar een echt, tijdelijk bestand. Het
            # minimumniveau is Error, want ook dan mag een correctie nooit in het log ontbreken.
            $script:logPath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().Guid).log"
            $loggedPath = "$TestDrive\gelogd.psd1"
            $logBlock = "Logging = @{ Path = '$script:logPath'; MinimumLevel = 'Error' }`n    Comparison"
            $content = (Get-Content -Path $configurationPath -Raw) -replace 'Comparison', $logBlock
            Set-Content -Path $loggedPath -Value $content
            $script:loggedParameters = @{
                Path = $loggedPath; Credential = $credential; WarningAction = 'SilentlyContinue'
            }

            $realLog = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
                (Get-Command -Name 'Write-ConfigDriftLog' -CommandType 'Function').ScriptBlock
            }
            Mock -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -MockWith {
                & $realLog @PesterBoundParameters
            }

            # Leest de correctieregels terug zoals een beheerder dat zou doen.
            function Read-TestCorrectionLog {
                foreach ($line in (Get-Content -Path $script:logPath -ErrorAction SilentlyContinue)) {
                    if ($line -match '^(\S+ \S+) \[\w+\] Correctie (gelukt|mislukt): (\{.*\})$') {
                        [pscustomobject]@{
                            Time = $Matches[1]; Outcome = $Matches[2]; Entry = $Matches[3] | ConvertFrom-Json
                        }
                    }
                }
            }

            $firewallFields = [ordered]@{
                Name = 'HTTP-In'; Enabled = 'True'; Direction = 'Inbound'; Action = 'Allow'
                Protocol = 'TCP'; LocalPort = @('8080', '8443')
            }
            $script:finding = New-TestFinding -Id 'los'
            $script:finding.ActualValue = [pscustomobject]$firewallFields
            $script:finding.DesiredValue = [pscustomobject]@{ Name = 'HTTP-In'; LocalPort = 80 }
        }

        It 'logt bij een geslaagde correctie server, sleutel, vorige en nieuwe waarde, ook onder het minimumniveau' {
            $script:finding | Repair-ConfigDrift @loggedParameters

            $logged = @(Read-TestCorrectionLog)
            $logged | Should -HaveCount 1
            $logged[0].Outcome | Should -Be 'gelukt'
            $logged[0].Time | Should -Match '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$'
            $logged[0].Entry.ComputerName | Should -Be 'web1'
            $logged[0].Entry.Key | Should -Be 'Registry:los'
            $logged[0].Entry.NewValue.LocalPort | Should -Be 80
            $logged[0].Entry.Changed | Should -BeTrue
        }

        It 'zet een samengestelde waarde volledig in het log, zonder System.Object[]' {
            $script:finding | Repair-ConfigDrift @loggedParameters

            $previous = @(Read-TestCorrectionLog)[0].Entry.PreviousValue
            foreach ($field in $firewallFields.Keys) {
                $previous.$field | Should -Be $firewallFields[$field]
            }
            Get-Content -Path $script:logPath -Raw | Should -Not -Match 'System\.'
        }

        It 'logt bij een mislukte correctie de vorige waarde met de reden' {
            $script:finding.Id = 'faalt'

            $script:finding | Repair-ConfigDrift @loggedParameters

            $logged = @(Read-TestCorrectionLog)
            $logged | Should -HaveCount 1
            $logged[0].Outcome | Should -Be 'mislukt'
            $logged[0].Entry.PreviousValue.LocalPort | Should -Be @('8080', '8443')
            $logged[0].Entry.Reason | Should -Be 'Toegang geweigerd'
        }

        It 'geeft de vorige en de nieuwe waarde ook terug als eigenschap' {
            $result = $script:finding | Repair-ConfigDrift @loggedParameters

            $result.Corrections[0].PreviousValue.LocalPort | Should -Be @('8080', '8443')
            $result.Corrections[0].NewValue.LocalPort | Should -Be 80
        }

        It 'schrijft in een droogloop geen wijzigingsregel, maar geeft wel beide waarden terug' {
            $result = $script:finding | Repair-ConfigDrift @loggedParameters -WhatIf

            Read-TestCorrectionLog | Should -BeNullOrEmpty
            $result.Corrections[0].Changed | Should -BeFalse
            $result.Corrections[0].PreviousValue.LocalPort | Should -Be @('8080', '8443')
            $result.Corrections[0].NewValue.LocalPort | Should -Be 80
        }

        It 'zet een wachtwoord nooit in het log, ook niet via de foutmelding' {
            Mock -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session' -MockWith {
                throw "Kan 'NieuwGeheim1' niet instellen"
            }
            $script:finding.ActualValue = [pscustomobject]@{ Name = 'DefaultPassword'; Value = 'OudGeheim1' }
            $script:finding.DesiredValue = [pscustomobject]@{ Name = 'DefaultPassword'; Value = 'NieuwGeheim1' }

            $script:finding | Repair-ConfigDrift @loggedParameters

            $text = Get-Content -Path $script:logPath -Raw
            $text | Should -Match 'verborgen'
            $text | Should -Not -Match 'Geheim1'
        }
    }

    Context 'de momentopname' {
        BeforeEach {
            # Elke test krijgt een eigen map voor de momentopnamen.
            $script:snapshotFolder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
            $snapshotConfiguration = "$TestDrive\momentopname.psd1"
            $snapshotBlock = "Snapshot = @{ Path = '$script:snapshotFolder' }`n    Comparison"
            $content = (Get-Content -Path $configurationPath -Raw) -replace 'Comparison', $snapshotBlock
            Set-Content -Path $snapshotConfiguration -Value $content
            $script:snapshotParameters = @{ Path = $snapshotConfiguration; Credential = $credential }

            $script:finding = New-TestFinding -Id 'los'
            $script:finding.ActualValue = [pscustomobject]@{ Name = 'los'; Value = 'Oud'; ValueType = 'String' }
            $script:finding.DesiredValue = [pscustomobject]@{ Name = 'los'; Value = 'Nieuw' }

            function Read-TestSnapshot {
                Get-ChildItem -Path $script:snapshotFolder -ErrorAction SilentlyContinue |
                    Get-Content | ConvertFrom-Json
            }
        }

        It 'schrijft de vorige toestand weg vóór de wijziging' {
            # Op het moment dat de Set-functie draait, moet het bestand er al staan.
            $script:savedBefore = $null
            Mock -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session' -MockWith {
                $script:savedBefore = Read-TestSnapshot
                [pscustomobject]@{ Changed = $true; Error = $null }
            }

            $result = $script:finding | Repair-ConfigDrift @snapshotParameters

            $script:savedBefore.ComputerName | Should -Be 'web1'
            $script:savedBefore.Key | Should -Be 'Registry:los'
            $script:savedBefore.PreviousValue.Value | Should -Be 'Oud'
            $script:savedBefore.PreviousValue.ValueType | Should -Be 'String'
            $script:savedBefore.SavedAt | Should -Not -BeNullOrEmpty
            $result.SnapshotPath | Should -Exist
        }

        It 'zet alle correcties van één ronde in één bestand, en een volgende ronde in een ander' {
            $findings = @((New-TestFinding -Id 'a'), (New-TestFinding -Id 'los'))

            $first = $findings | Repair-ConfigDrift @snapshotParameters
            $second = $findings | Repair-ConfigDrift @snapshotParameters

            @(Get-Content -Path $first.SnapshotPath) | Should -HaveCount 2
            $second.SnapshotPath | Should -Not -Be $first.SnapshotPath
        }

        It 'schrijft met -WhatIf geen momentopname' {
            $result = $script:finding | Repair-ConfigDrift @snapshotParameters -WhatIf

            $script:snapshotFolder | Should -Not -Exist
            $result.SnapshotPath | Should -BeNullOrEmpty
        }

        It 'laat na een mislukte correctie een bruikbare momentopname achter' {
            $script:finding.Id = 'faalt'

            $result = $script:finding | Repair-ConfigDrift @snapshotParameters

            $result.Corrections[0].Outcome | Should -Be 'Failed'
            $path = $result.SnapshotPath
            $entry = InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ Path = $path } -ScriptBlock {
                param($Path)
                Import-ConfigDriftSnapshot -Path $Path
            }
            $entry.Id | Should -Be 'faalt'
            $entry.PreviousValue.Value | Should -Be 'Oud'
        }

        It 'wijzigt niets als de momentopname niet geschreven kan worden' {
            # Een bestand op de plaats van de map: aanmaken mislukt altijd.
            Set-Content -Path $script:snapshotFolder -Value 'blokkeert'

            $result = $script:finding | Repair-ConfigDrift @snapshotParameters

            $script:executed | Should -BeNullOrEmpty
            $result.Corrections[0].Outcome | Should -Be 'Failed'
            $result.Corrections[0].Reason | Should -BeLike '*momentopname*niets gewijzigd*'
        }

        It 'bewaart niets van een overgeslagen instelling' {
            $result = New-TestFinding -Id 'Beschermd' -Type 'Service' | Repair-ConfigDrift @snapshotParameters

            $result.SnapshotPath | Should -BeNullOrEmpty
        }

        It 'kiest standaard de map snapshots naast het logbestand' {
            $path = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
                $logSetting = [pscustomobject]@{ Path = 'C:\x\logs\a.log' }
                Mock -CommandName 'Get-ConfigDriftLogSetting' -MockWith { $logSetting }
                New-ConfigDriftSnapshotPath -Configuration ([pscustomobject]@{ Snapshot = @{} })
            }

            $path | Should -Match '^C:\\x\\logs\\snapshots\\snapshot-\d{8}-\d{6}-\d{3}\.jsonl$'
        }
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
