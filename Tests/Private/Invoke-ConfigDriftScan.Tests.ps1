BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Een geldige configuratie met drie servers. Elke server wil één registerwaarde.
    $configurationPath = "$TestDrive\scan.psd1"
    Set-Content -Path $configurationPath -Value @'
@{
    Logging = @{ MinimumLevel = 'Warning' }
    Comparison = @{ Registry = 'Strict' }
    Hosts = @(
        @{ Name = 'web1' }
        @{ Name = 'web2' }
        @{ Name = 'file1'; Roles = @('FileServer') }
    )
    Baseline = @{
        Registry = @(@{ Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Environment'; Value = 'Prod'; Severity = 'Low' })
    }
    Roles = @{
        FileServer = @{ Registry = @(@{ Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Share'; Value = 'Data' }) }
    }
}
'@

    # Het nagebootste wachtwoord gaat nergens heen: alle verbindingen zijn nagebootst.
    $credential = [pscredential]::new('Administrator', [securestring]::new())

    $contosoKey = 'Registry:HKLM:\SOFTWARE\Contoso'

    # De scan is een interne functie, dus ze wordt binnen de module opgeroepen.
    function Invoke-TestScan {
        param([string]$Path = $configurationPath, [hashtable]$Extra = @{})
        $scanParameters = @{ Path = $Path; Credential = $credential } + $Extra
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ ScanParameters = $scanParameters } -ScriptBlock {
            param($ScanParameters)
            Invoke-ConfigDriftScan @ScanParameters
        }
    }

    # Een nagebootst antwoord van de registerplugin.
    function New-TestAnswer {
        param([string]$Name, [string]$Value, [bool]$Exists = $true, [string]$ErrorMessage)
        [pscustomobject]@{
            Key = "$contosoKey\$Name"; Exists = $Exists; Error = $ErrorMessage; Name = $Name; Value = $Value
        }
    }
}

Describe 'Invoke-ConfigDriftScan' {
    BeforeEach {
        # Per test aan te passen: welke servers uitstaan, en wat elke server antwoordt.
        $script:offline = @()
        $script:droppedAtStart = @()
        $script:answers = @{
            web1  = @(New-TestAnswer -Name 'Environment' -Value 'Prod')
            web2  = @(New-TestAnswer -Name 'Environment' -Value 'Prod')
            file1 = @(
                New-TestAnswer -Name 'Environment' -Value 'Prod'
                New-TestAnswer -Name 'Share' -Value 'Data'
            )
        }

        Mock -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift'
        Mock -CommandName 'New-PSSession' -ModuleName 'ConfigDrift' -MockWith {
            foreach ($name in $ComputerName) {
                if ($name -in $script:offline) {
                    $target = [pscustomobject]@{ ConnectionInfo = [pscustomobject]@{ ComputerName = $name } }
                    # Zoals de echte cmdlet: een fout melden zonder af te breken.
                    Write-Error -Message 'Server staat uit' -TargetObject $target -ErrorAction SilentlyContinue
                }
                else {
                    [pscustomobject]@{ ComputerName = $name; InstanceId = [guid]::NewGuid() }
                }
            }
        }
        Mock -CommandName 'Remove-PSSession' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session'
        # De eerste aanroep vraagt elke server naar zijn sessienummer (zonder argumenten). De
        # volgende haalt de toestand op. Elk antwoord draagt het nummer van zijn sessie.
        Mock -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session' -MockWith {
            foreach ($singleSession in $Session) {
                if ($null -eq $ArgumentList) {
                    if ($singleSession.ComputerName -notin $script:droppedAtStart) {
                        [pscustomobject]@{
                            RemoteId   = "id-$($singleSession.ComputerName)"
                            RunspaceId = $singleSession.InstanceId
                        }
                    }
                    continue
                }
                foreach ($answer in $script:answers[$singleSession.ComputerName]) {
                    $answer | Add-Member -NotePropertyName 'RunspaceId' -NotePropertyValue $singleSession.InstanceId
                    $answer
                }
            }
        }
    }

    It 'geeft voor elke server bevindingen terug, in de volgorde van de configuratie' {
        $findings = @(Invoke-TestScan)

        $findings.ComputerName | Should -Be @('web1', 'web2', 'file1', 'file1')
    }

    It 'geeft overal Compliant als alles klopt' {
        $findings = @(Invoke-TestScan)

        $findings | Should -HaveCount 4
        $findings.State | Sort-Object -Unique | Should -Be 'Compliant'
    }

    It 'herkent een mengeling van alle vijf toestanden' {
        $script:answers = @{
            web1  = @(New-TestAnswer -Name 'Environment' -Value 'Test')
            web2  = @(
                New-TestAnswer -Name 'Environment' -Exists $false
                New-TestAnswer -Name 'Extra' -Value 'x'
            )
            file1 = @(
                New-TestAnswer -Name 'Environment' -Value 'Prod'
                New-TestAnswer -Name 'Share' -Exists $false -ErrorMessage 'Toegang geweigerd'
            )
        }

        $findings = @(Invoke-TestScan)

        $findings.State | Should -Be @('Drifted', 'Missing', 'Unexpected', 'Compliant', 'Error')
    }

    It 'doet per soort instelling één Invoke-Command over alle sessies, en vraagt in Strict ook de rest' {
        $null = Invoke-TestScan -Extra @{ ThrottleLimit = 2 }

        $invokeParameters = @{
            CommandName     = 'Invoke-Command'
            ModuleName      = 'ConfigDrift'
            Times           = 1
            Exactly         = $true
            ParameterFilter = {
                $null -ne $ArgumentList -and $Session.Count -eq 3 -and $ThrottleLimit -eq 2 -and
                $ArgumentList[1]['id-file1'].Key -contains 'Registry:HKLM:\SOFTWARE\Contoso\Share' -and
                $ArgumentList[1]['id-web1'].Key -notcontains 'Registry:HKLM:\SOFTWARE\Contoso\Share' -and
                $ArgumentList[2] -eq $true
            }
        }
        Should -Invoke @invokeParameters
        # Plus één keer om de sessienummers op te vragen.
        Should -Invoke -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -Times 2 -Exactly
    }

    It 'logt een instelling die niet gelezen kon worden' {
        $script:answers.web1 = @(New-TestAnswer -Name 'Environment' -Exists $false -ErrorMessage 'Toegang geweigerd')

        $null = Invoke-TestScan

        Should -Invoke -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -ParameterFilter {
            $Level -eq 'Warning' -and $Message -like '*web1*Toegang geweigerd*'
        }
    }

    Context 'een server is niet bereikbaar' {
        BeforeEach {
            $script:offline = @('web2')
        }

        It 'scant de andere servers gewoon verder' {
            $findings = @(Invoke-TestScan)

            ($findings | Where-Object -Property ComputerName -EQ 'web1').State | Should -Be 'Compliant'
            ($findings | Where-Object -Property ComputerName -EQ 'file1') | Should -HaveCount 2
        }

        It 'geeft die server Error met ernst High, ook als de configuratie Low zegt' {
            $findings = @(Invoke-TestScan)

            $finding = @($findings | Where-Object -Property ComputerName -EQ 'web2')
            $finding | Should -HaveCount 1
            $finding[0].State | Should -Be 'Error'
            $finding[0].Severity | Should -Be 'High'
            $finding[0].Difference | Should -BeLike '*Geen verbinding*Server staat uit*'
        }

        It 'loopt ook door als de aanroeper -ErrorAction Stop gebruikt' {
            @(Invoke-TestScan -Extra @{ ErrorAction = 'Stop' }) | Should -HaveCount 4
        }

        It 'logt welke server overgeslagen is' {
            $null = Invoke-TestScan

            $logFilter = { $Level -eq 'Warning' -and $Message -like "*'web2' wordt overgeslagen*" }
            $logParameters = @{ CommandName = 'Write-ConfigDriftLog'; ModuleName = 'ConfigDrift' }
            Should -Invoke @logParameters -Times 1 -Exactly -ParameterFilter $logFilter
        }

        It 'geeft enkel Error als geen enkele server bereikbaar is' {
            $script:offline = @('web1', 'web2', 'file1')

            $findings = @(Invoke-TestScan)

            $findings | Should -HaveCount 4
            $findings.State | Sort-Object -Unique | Should -Be 'Error'
        }
    }

    It 'geeft Error voor een server waarvan de verbinding halverwege wegvalt, en gaat verder' {
        $script:answers.web1 = @()

        $findings = @(Invoke-TestScan)

        $findings.State | Should -Be @('Error', 'Compliant', 'Compliant', 'Compliant')
        $findings[0].Difference | Should -BeLike '*geen antwoord*'
    }

    It 'geeft Error voor een soort instelling zonder plugin' {
        Mock -CommandName 'Get-ConfigDriftPlugin' -ModuleName 'ConfigDrift'

        $findings = @(Invoke-TestScan)

        $findings | Should -HaveCount 4
        $findings[0].State | Should -Be 'Error'
        $findings[0].Difference | Should -BeLike "*geen plugin voor het type 'Registry'*"
    }

    Context 'sessies' {
        It 'opent alle sessies in één keer en sluit ze allemaal' {
            $null = Invoke-TestScan -Extra @{ ThrottleLimit = 2 }

            Should -Invoke -CommandName 'New-PSSession' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
                $ComputerName.Count -eq 3 -and $ThrottleLimit -eq 2
            }
            $closeParameters = @{ CommandName = 'Remove-PSSession'; ModuleName = 'ConfigDrift' }
            Should -Invoke @closeParameters -Times 1 -Exactly -ParameterFilter { $Session.Count -eq 3 }
        }

        It 'sluit de sessies ook als er halverwege iets misloopt' {
            $mockParameters = @{ CommandName = 'Get-ConfigDriftActualState'; ModuleName = 'ConfigDrift' }
            Mock @mockParameters -MockWith { throw 'Onverwacht' }

            { Invoke-TestScan } |
                Should -Throw -ExpectedMessage 'Onverwacht'

            Should -Invoke -CommandName 'Remove-PSSession' -ModuleName 'ConfigDrift' -Times 1 -Exactly
        }

        It 'sluit de sessies ook als het al misloopt bij het opvragen van de sessienummers' {
            Mock -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -RemoveParameterType 'Session' -MockWith {
                throw 'Onverwacht'
            }

            { Invoke-TestScan } | Should -Throw -ExpectedMessage 'Onverwacht'

            $closeParameters = @{ CommandName = 'Remove-PSSession'; ModuleName = 'ConfigDrift' }
            Should -Invoke @closeParameters -Times 1 -Exactly -ParameterFilter { $Session.Count -eq 3 }
        }

        It 'sluit de sessie van een server die meteen na het verbinden wegvalt, en slaat hem over' {
            $script:droppedAtStart = @('web2')

            $findings = @(Invoke-TestScan)

            $findings.State | Should -Be @('Compliant', 'Error', 'Compliant', 'Compliant')
            $closeParameters = @{ CommandName = 'Remove-PSSession'; ModuleName = 'ConfigDrift' }
            Should -Invoke @closeParameters -Times 1 -Exactly -ParameterFilter { $Session.ComputerName -eq 'web2' }
        }

        It 'sluit de sessies ook in een droogloop, want Remove-PSSession kent zelf -WhatIf' {
            # Zoals binnen Repair-ConfigDrift -WhatIf: de voorkeur staat op droogloop.
            $scopeParameters = @{ ScanParameters = @{ Path = $configurationPath; Credential = $credential } }
            $null = InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
                param($ScanParameters)
                $WhatIfPreference = $true
                Invoke-ConfigDriftScan @ScanParameters
            }

            $closeParameters = @{ CommandName = 'Remove-PSSession'; ModuleName = 'ConfigDrift' }
            Should -Invoke @closeParameters -Times 1 -Exactly -ParameterFilter { $WhatIf -eq $false }
        }

        It 'start niets als de configuratie ongeldig is' {
            $faultyPath = Join-Path -Path $PSScriptRoot -ChildPath '..\Fixtures\fout-onbekende-rol.psd1'

            { Invoke-TestScan -Path $faultyPath } | Should -Throw

            Should -Invoke -CommandName 'New-PSSession' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        }
    }

    Context 'de beschermde lijst' {
        BeforeEach {
            # Dezelfde configuratie, maar met een beschermde lijst en een WinRM-regel die de
            # configuratie zelf als gewone, onbeschermde instelling opgeeft.
            $protectedPath = "$TestDrive\beschermd.psd1"
            Set-Content -Path $protectedPath -Value @'
@{
    Comparison = @{ Registry = 'Strict' }
    Protected = @('Registry:HKLM:\SOFTWARE\Contoso\Share')
    Hosts = @(
        @{ Name = 'web1'; Roles = @('Web') }
        @{ Name = 'web2' }
        @{ Name = 'file1'; Roles = @('FileServer') }
    )
    Baseline = @{
        Registry = @(@{ Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Environment'; Value = 'Prod' })
    }
    Roles = @{
        Web = @{ Firewall = @(@{ Name = 'WINRM-HTTP-In-TCP'; Protected = $false }) }
        FileServer = @{ Registry = @(@{ Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Share'; Value = 'Data' }) }
    }
}
'@
            $script:answers.web1 = @(
                New-TestAnswer -Name 'Environment' -Value 'Prod'
                [pscustomobject]@{ Key = 'Firewall:WINRM-HTTP-In-TCP'; Exists = $false; Error = $null }
            )
            Mock -CommandName 'Get-ConfigDriftPlugin' -ModuleName 'ConfigDrift' -MockWith {
                foreach ($type in 'Registry', 'Firewall') {
                    [pscustomobject]@{
                        Type         = $type
                        GetFunction  = 'Get-ConfigDriftRegistryState'
                        TestFunction = 'Test-ConfigDriftRegistryState'
                        SetFunction  = 'Set-ConfigDriftRegistryState'
                    }
                }
            }
        }

        It 'zet Protected op elke bevinding, voor elk type' {
            $findings = @(Invoke-TestScan -Path $protectedPath)

            $byKey = @{}
            foreach ($finding in $findings) {
                $byKey["$($finding.ComputerName)/$($finding.Type):$($finding.Id)"] = $finding.Protected
            }
            $byKey['file1/Registry:HKLM:\SOFTWARE\Contoso\Share'] | Should -BeTrue
            $byKey['file1/Registry:HKLM:\SOFTWARE\Contoso\Environment'] | Should -BeFalse
            $byKey['web1/Firewall:WINRM-HTTP-In-TCP'] | Should -BeTrue
        }

        It 'beschermt de WinRM-regel ook al beweert de configuratie het tegendeel' {
            $finding = Invoke-TestScan -Path $protectedPath | Where-Object -Property Id -EQ 'WINRM-HTTP-In-TCP'

            $finding.State | Should -Be 'Missing'
            $finding.Protected | Should -BeTrue
        }

        It 'beschermt ook een bevinding van een server die niet bereikbaar is' {
            $script:offline = @('file1')

            $finding = Invoke-TestScan -Path $protectedPath | Where-Object -Property Id -Like '*Share'

            $finding.State | Should -Be 'Error'
            $finding.Protected | Should -BeTrue
        }
    }

    It 'neemt de loginstelling uit de configuratie over' {
        $null = Invoke-TestScan

        $logSetting = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock { Get-ConfigDriftLogSetting }
        $logSetting.MinimumLevel | Should -Be 'Warning'
    }
}
