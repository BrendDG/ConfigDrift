BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    $configurationPath = "$TestDrive\herstel.psd1"
    Set-Content -Path $configurationPath -Value @'
@{
    Comparison = @{}
    Protected  = @('Registry:HKLM:\SOFTWARE\ConfigDriftTest\Beschermd')
    Hosts      = @(@{ Name = 'web1' }, @{ Name = 'web2' })
    Baseline   = @{}
    Roles      = @{}
}
'@
    $credential = [pscredential]::new('Administrator', [securestring]::new())
    $folder = 'HKLM:\SOFTWARE\ConfigDriftTest'

    # Een bevinding zoals Repair-ConfigDrift ze vlak voor de correctie bewaart.
    function New-TestFinding {
        param([string]$Type, [string]$Id, [object]$Previous, [object]$New, [string]$ComputerName = 'web1')
        [pscustomobject]@{
            ComputerName = $ComputerName; Type = $Type; Id = $Id; Severity = 'Medium'; Timestamp = Get-Date
            State = $Previous ? 'Drifted' : 'Missing'
            ActualValue = $Previous ? [pscustomobject]$Previous : $null
            DesiredValue = $New ? [pscustomobject]$New : $null
        }
    }

    function New-TestRegistryFinding {
        param([string]$Name = 'Kleur', [object]$Old = 'Rood', [string]$ValueType = 'String', [switch]$DidNotExist)
        $previous = $DidNotExist ? $null : @{ Path = $folder; Name = $Name; Value = $Old; ValueType = $ValueType }
        $new = @{ Path = $folder; Name = $Name; Value = 'Blauw'; ValueType = $ValueType }
        New-TestFinding -Type 'Registry' -Id "$folder\$Name" -Previous $previous -New $new
    }

    # Schrijft een echte momentopname met de echte functie, en zet ze terug.
    function Invoke-TestRestore {
        param([object[]]$Finding, [switch]$WhatIf)
        $path = Join-Path -Path $TestDrive -ChildPath "snapshot-$([guid]::NewGuid().Guid).jsonl"
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ Path = $path; Findings = $Finding } -ScriptBlock {
            param($Path, $Findings)
            foreach ($singleFinding in $Findings) {
                Write-ConfigDriftSnapshot -Path $Path -Finding $singleFinding
            }
        }
        $restoreParameters = @{
            SnapshotPath = $path; Path = $configurationPath; Credential = $credential; WhatIf = $WhatIf.IsPresent
        }
        Restore-ConfigDrift @restoreParameters
    }
}

Describe 'Restore-ConfigDrift' {
    # Alle cmdlets die iets wijzigen, zijn nagebootst: het echte register en de echte firewall
    # blijven ongemoeid. De Set-functies van de plugins zijn wel de echte.
    BeforeEach {
        $script:changes = [System.Collections.Generic.List[string]]::new()
        $module = @{ ModuleName = 'ConfigDrift' }

        Mock @module -CommandName 'Write-ConfigDriftLog'
        Mock @module -CommandName 'New-ConfigDriftSession' -MockWith {
            foreach ($name in $ComputerName) {
                [pscustomobject]@{ ComputerName = $name; Session = [pscustomobject]@{ ComputerName = $name } }
            }
        }
        Mock @module -CommandName 'Remove-PSSession' -RemoveParameterType 'Session'
        Mock @module -CommandName 'Invoke-Command' -RemoveParameterType 'Session' -MockWith {
            & $ScriptBlock @ArgumentList
        }

        $registryFilter = @{ ParameterFilter = { $LiteralPath -like 'HKLM:*' } }
        Mock @module @registryFilter -CommandName 'Test-Path' -MockWith { $true }
        Mock @module @registryFilter -CommandName 'Get-Item' -MockWith {
            $fakeKey = [pscustomobject]@{}
            $fakeKey | Add-Member -MemberType ScriptMethod -Name 'GetValueNames' -Value { @('Kleur') } -PassThru
        }
        Mock @module -CommandName 'New-Item' -MockWith { $script:changes.Add('sleutel') }
        Mock @module -CommandName 'New-ItemProperty' -MockWith {
            $script:changes.Add("zet $Name=$($Value -join ',') ($PropertyType)")
        }
        Mock @module -CommandName 'Remove-ItemProperty' -MockWith { $script:changes.Add("wis $Name") }

        Mock @module -CommandName 'Get-NetFirewallRule' -MockWith { [pscustomobject]@{ Name = $Name } }
        Mock @module -CommandName 'New-NetFirewallRule' -MockWith { $script:changes.Add('nieuwe regel') }
        Mock @module -CommandName 'Set-NetFirewallRule' -MockWith {
            $script:changes.Add("regel $Name $Enabled $Protocol $($LocalPort -join ',')")
        }
        Mock @module -CommandName 'Remove-NetFirewallRule' -MockWith { $script:changes.Add("wis regel $Name") }
        Mock @module -CommandName 'Disable-NetFirewallRule' -MockWith { $script:changes.Add('regel uit') }
    }

    Context 'register' {
        It 'zet de vorige waarde terug met haar type, bij <Case>' -ForEach @(
            @{ Case = 'tekst'; Old = 'Rood'; ValueType = 'String'; Expected = 'zet Kleur=Rood (String)' }
            @{ Case = 'een getal'; Old = 5; ValueType = 'DWord'; Expected = 'zet Kleur=5 (DWord)' }
            @{ Case = 'een lijst'; Old = @('a', 'b'); ValueType = 'MultiString'
                Expected = 'zet Kleur=a,b (MultiString)'
            }
            @{ Case = 'een lege tekst'; Old = ''; ValueType = 'String'; Expected = 'zet Kleur= (String)' }
        ) {
            $result = Invoke-TestRestore -Finding (New-TestRegistryFinding -Old $Old -ValueType $ValueType)

            $result.Outcome | Should -Be 'Restored'
            $script:changes | Should -Be @($Expected)
        }

        It 'leest een tekst die op een datum lijkt exact terug' -Skip:($PSVersionTable.PSVersion -lt '7.5') {
            $null = Invoke-TestRestore -Finding (New-TestRegistryFinding -Old '2026-12-31T10:00:00Z')

            $script:changes | Should -Be @('zet Kleur=2026-12-31T10:00:00Z (String)')
        }

        It 'verwijdert een waarde die er voor de correctie niet was' {
            $result = Invoke-TestRestore -Finding (New-TestRegistryFinding -DidNotExist)

            $result.Outcome | Should -Be 'Restored'
            $script:changes | Should -Be @('wis Kleur')
        }
    }

    Context 'firewall' {
        BeforeEach {
            $oldRule = @{
                Name = 'HTTP-In'; Enabled = 'False'; Direction = 'Inbound'; Action = 'Allow'
                Protocol = 'TCP'; LocalPort = @('8080', '8443')
            }
            $newRule = @{ Name = 'HTTP-In'; Enabled = 'True'; LocalPort = 80; Protocol = 'TCP' }
        }

        It 'zet alle velden van de vorige regel terug, ook dat ze uitgeschakeld was' {
            $finding = New-TestFinding -Type 'Firewall' -Id 'HTTP-In' -Previous $oldRule -New $newRule

            $result = Invoke-TestRestore -Finding $finding

            $result.Outcome | Should -Be 'Restored'
            $script:changes | Should -Be @('regel HTTP-In False TCP 8080,8443')
        }

        It 'verwijdert een regel die er voor de correctie niet was' {
            $finding = New-TestFinding -Type 'Firewall' -Id 'HTTP-In' -New $newRule

            $null = Invoke-TestRestore -Finding $finding

            $script:changes | Should -Be @('wis regel HTTP-In')
        }
    }

    It 'zet de laatste correctie eerst terug' {
        $findings = @((New-TestRegistryFinding -Name 'Eerst'), (New-TestRegistryFinding -Name 'Laatst'))

        $null = Invoke-TestRestore -Finding $findings

        $script:changes | Should -Be @('zet Laatst=Rood (String)', 'zet Eerst=Rood (String)')
    }

    Context 'wat niet teruggezet wordt' {
        It 'slaat <Case> over met een reden, en wijzigt niets' -ForEach @(
            @{ Case = 'software'; Type = 'Software'; Id = '7zip'; Previous = @{ Name = '7zip'; Version = '25.0.0' }
                Reason = '*geen garantie op dezelfde versie*installatiekeuzes*'
            }
            @{ Case = 'een service'; Type = 'Service'; Id = 'W32Time'; Previous = @{ Status = 'Stopped' }
                Reason = "*'Service' kan niet automatisch teruggezet worden*"
            }
            @{ Case = 'een instelling uit de beschermde lijst'; Type = 'Registry'
                Id = 'HKLM:\SOFTWARE\ConfigDriftTest\Beschermd'; Previous = @{ Value = 'x' }; Reason = 'Beschermd*'
            }
            @{ Case = 'de WinRM-regel'; Type = 'Firewall'; Id = 'WINRM-HTTP-In-TCP'
                Previous = @{ Name = 'WINRM-HTTP-In-TCP'; Enabled = 'False' }; Reason = 'Beschermd*'
            }
            @{ Case = 'een geheim'; Type = 'Registry'; Id = 'HKLM:\SOFTWARE\ConfigDriftTest\Password'
                Previous = @{ Name = 'Password'; Value = 'Hallo123' }; Reason = '*geheim*niet bewaard*'
            }
        ) {
            $finding = New-TestFinding -Type $Type -Id $Id -Previous $Previous -New @{ Name = 'x' }

            $result = Invoke-TestRestore -Finding $finding

            $result.Outcome | Should -Be 'Skipped'
            $result.Reason | Should -BeLike $Reason
            $script:changes | Should -BeNullOrEmpty
            Should -Invoke -CommandName 'New-ConfigDriftSession' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        }

        It 'maakt geen verbinding met een server die niet in de configuratie staat' {
            $finding = New-TestRegistryFinding
            $finding.ComputerName = 'vreemd'

            $result = Invoke-TestRestore -Finding $finding

            $result.Reason | Should -BeLike "*'vreemd' staat niet in de configuratie*"
            Should -Invoke -CommandName 'New-ConfigDriftSession' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        }
    }

    It 'wijzigt niets met -WhatIf, en opent zelfs geen verbinding' {
        $findings = @((New-TestRegistryFinding), (New-TestRegistryFinding -DidNotExist))

        $results = Invoke-TestRestore -Finding $findings -WhatIf

        $results.Outcome | Should -Be @('WhatIf', 'WhatIf')
        $script:changes | Should -BeNullOrEmpty
        Should -Invoke -CommandName 'New-ConfigDriftSession' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        Should -Invoke -CommandName 'Invoke-Command' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'gaat na een mislukking door, logt ze en sluit de sessies' {
        Mock -CommandName 'New-ItemProperty' -ModuleName 'ConfigDrift' -MockWith {
            throw 'Toegang geweigerd'
        } -ParameterFilter { $Name -eq 'Laatst' }
        $findings = @((New-TestRegistryFinding -Name 'Eerst'), (New-TestRegistryFinding -Name 'Laatst'))

        $results = Invoke-TestRestore -Finding $findings

        $results.Outcome | Should -Be @('Failed', 'Restored')
        $logFilter = { $Message -like 'Terugzetten mislukt*Laatst*Toegang geweigerd*' }
        Should -Invoke -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift' -ParameterFilter $logFilter
        Should -Invoke -CommandName 'Remove-PSSession' -ModuleName 'ConfigDrift' -Times 1 -Exactly
    }

    It 'zet niets terug als de momentopname <Case>' -ForEach @(
        @{ Case = 'niet bestaat'; Content = $null; Expected = '*bestaat niet*' }
        @{ Case = 'beschadigd is'; Content = "{`"ComputerName`":`"web1`""; Expected = '*Regel 1*niet leesbaar*' }
        @{ Case = 'onvolledig is'; Content = '{"ComputerName":"web1"}'; Expected = '*Regel 1*onvolledig*' }
    ) {
        $path = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().Guid).jsonl"
        if ($Content) {
            Set-Content -Path $path -Value $Content
        }

        { Restore-ConfigDrift -SnapshotPath $path -Path $configurationPath -Credential $credential } |
            Should -Throw -ExpectedMessage $Expected
        $script:changes | Should -BeNullOrEmpty
    }
}
