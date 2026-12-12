BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Een gewenste instelling, zoals Merge-ConfigDriftDesiredState ze teruggeeft.
    function New-TestDesired {
        param([string]$Key, [hashtable]$Properties = @{})
        [pscustomobject]@{ Key = $Key; Properties = $Properties }
    }

    # Een werkelijke instelling, zoals een plugin ze teruggeeft.
    function New-TestActual {
        param([string]$Key, [bool]$Exists = $true, [string]$ErrorMessage, [hashtable]$Field = @{})
        $actual = @{ Key = $Key; Exists = $Exists; Error = $ErrorMessage } + $Field
        [pscustomobject]$actual
    }

    function Get-TestFinding {
        param([object[]]$Desired = @(), [object[]]$Actual = @(), [hashtable]$Extra = @{})
        $compareParameters = @{
            ComputerName    = 'web1'
            DesiredState    = $Desired
            ActualState     = $Actual
            PropertyMessage = [ordered]@{
                Status = 'Status is {0}, verwacht {1}.'
                Color  = 'Kleur is {0}, verwacht {1}.'
            }
        } + $Extra
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ CompareParameters = $compareParameters } -ScriptBlock {
            param($CompareParameters)
            Compare-ConfigDriftResource @CompareParameters
        }
    }
}

# Deze tests gebruiken een verzonnen type, 'Voorbeeld'. Zo staat vast dat de motor geen plugin nodig heeft.
Describe 'Compare-ConfigDriftResource' {
    Context 'de vijf toestanden' {
        It 'geeft Compliant als gewenst en werkelijk gelijk zijn' {
            $desired = New-TestDesired -Key 'Voorbeeld:a' -Properties @{ Status = 'Aan' }
            $actual = New-TestActual -Key 'Voorbeeld:a' -Field @{ Status = 'Aan' }

            $finding = Get-TestFinding -Desired $desired -Actual $actual

            $finding.State | Should -Be 'Compliant'
            $finding.Difference | Should -Be 'Komt overeen.'
        }

        It 'geeft Drifted als de instelling bestaat maar afwijkt' {
            $desired = New-TestDesired -Key 'Voorbeeld:a' -Properties @{ Status = 'Aan' }
            $actual = New-TestActual -Key 'Voorbeeld:a' -Field @{ Status = 'Uit' }

            $finding = Get-TestFinding -Desired $desired -Actual $actual

            $finding.State | Should -Be 'Drifted'
            $finding.Difference | Should -Be 'Status is Uit, verwacht Aan.'
        }

        It 'geeft Missing als de instelling niet op de server bestaat' {
            $desired = New-TestDesired -Key 'Voorbeeld:a' -Properties @{ Status = 'Aan' }
            $actual = New-TestActual -Key 'Voorbeeld:a' -Exists $false

            $finding = Get-TestFinding -Desired $desired -Actual $actual

            $finding.State | Should -Be 'Missing'
            $finding.ActualValue | Should -BeNullOrEmpty
            $finding.Difference | Should -Be "Ontbreekt op de server. Verwacht: Status = 'Aan'."
        }

        It 'geeft Unexpected als de instelling enkel op de server staat, in Strict' {
            $actual = New-TestActual -Key 'Voorbeeld:extra' -Field @{ Status = 'Aan' }

            $finding = Get-TestFinding -Actual $actual -Extra @{ Comparison = @{ Voorbeeld = 'Strict' } }

            $finding.State | Should -Be 'Unexpected'
            $finding.DesiredValue | Should -BeNullOrEmpty
            $finding.ActualValue.Status | Should -Be 'Aan'
            $finding.Difference | Should -Be 'Staat op de server, maar niet in de configuratie.'
        }

        It 'geeft Error als de plugin een leesfout teruggaf' {
            $desired = New-TestDesired -Key 'Voorbeeld:a' -Properties @{ Status = 'Aan' }
            $actual = New-TestActual -Key 'Voorbeeld:a' -Exists $false -ErrorMessage 'Toegang geweigerd'

            $finding = Get-TestFinding -Desired $desired -Actual $actual

            $finding.State | Should -Be 'Error'
            $finding.Difference | Should -Be 'Kon niet gelezen worden: Toegang geweigerd'
        }
    }

    Context 'Lenient tegenover Strict op dezelfde gegevens' {
        BeforeEach {
            $desired = New-TestDesired -Key 'Voorbeeld:a' -Properties @{ Status = 'Aan' }
            $actual = @(
                New-TestActual -Key 'Voorbeeld:a' -Field @{ Status = 'Aan' }
                New-TestActual -Key 'Voorbeeld:extra' -Field @{ Status = 'Aan' }
            )
        }

        It 'negeert in <Case> wat niet in de configuratie staat' -ForEach @(
            @{ Case = 'Lenient'; Comparison = @{ Voorbeeld = 'Lenient' } }
            @{ Case = 'een configuratie zonder modus'; Comparison = @{} }
            @{ Case = 'een configuratie met enkel een modus voor een ander type'; Comparison = @{ Ander = 'Strict' } }
        ) {
            $findings = @(Get-TestFinding -Desired $desired -Actual $actual -Extra @{ Comparison = $Comparison })

            $findings | Should -HaveCount 1
            $findings[0].Id | Should -Be 'a'
        }

        It 'meldt dat in Strict wel' {
            $extra = @{ Comparison = @{ Voorbeeld = 'Strict' } }

            $findings = @(Get-TestFinding -Desired $desired -Actual $actual -Extra $extra)

            $findings | Should -HaveCount 2
            $findings.State | Should -Be @('Compliant', 'Unexpected')
            $findings[1].Id | Should -Be 'extra'
        }
    }

    Context 'de sleutel' {
        It 'splitst op de eerste dubbele punt' {
            $desired = New-TestDesired -Key 'Voorbeeld:HKLM:\A:B'
            $actual = New-TestActual -Key 'Voorbeeld:HKLM:\A:B'

            $finding = Get-TestFinding -Desired $desired -Actual $actual

            $finding.Type | Should -Be 'Voorbeeld'
            $finding.Id | Should -Be 'HKLM:\A:B'
        }

        It 'koppelt zonder op hoofdletters te letten' {
            $desired = New-TestDesired -Key 'Voorbeeld:ABC'
            $actual = New-TestActual -Key 'voorbeeld:abc'

            $findings = @(Get-TestFinding -Desired $desired -Actual $actual -Extra @{
                Comparison = @{ Voorbeeld = 'Strict' }
            })

            $findings | Should -HaveCount 1
            $findings[0].State | Should -Be 'Compliant'
        }
    }

    Context 'welke velden meetellen' {
        It 'vergelijkt enkel de velden die de configuratie opgeeft' {
            $desired = New-TestDesired -Key 'Voorbeeld:a' -Properties @{ Status = 'Aan' }
            $actual = New-TestActual -Key 'Voorbeeld:a' -Field @{ Status = 'Aan'; Color = 'Rood' }

            (Get-TestFinding -Desired $desired -Actual $actual).State | Should -Be 'Compliant'
        }

        It 'beschrijft alle verschillen in één regel' {
            $desired = New-TestDesired -Key 'Voorbeeld:a' -Properties @{ Status = 'Aan'; Color = 'Blauw' }
            $actual = New-TestActual -Key 'Voorbeeld:a' -Field @{ Status = 'Uit'; Color = 'Rood' }

            $finding = Get-TestFinding -Desired $desired -Actual $actual

            $finding.Difference | Should -Be 'Status is Uit, verwacht Aan. Kleur is Rood, verwacht Blauw.'
        }

        It 'let enkel op hoofdletters als de plugin dat vraagt' {
            $desired = New-TestDesired -Key 'Voorbeeld:a' -Properties @{ Status = 'Aan' }
            $actual = New-TestActual -Key 'Voorbeeld:a' -Field @{ Status = 'AAN' }

            (Get-TestFinding -Desired $desired -Actual $actual).State | Should -Be 'Compliant'
            $extra = @{ CaseSensitiveProperty = @('Status') }
            (Get-TestFinding -Desired $desired -Actual $actual -Extra $extra).State | Should -Be 'Drifted'
        }

        It 'houdt stuurvelden en velden van remoting uit de waarden' {
            $properties = @{ Status = 'Aan'; Severity = 'High'; DependsOn = @('Voorbeeld:b'); Id = 'a' }
            $desired = New-TestDesired -Key 'Voorbeeld:a' -Properties $properties
            $field = @{ Status = 'Aan'; PSComputerName = 'web1'; RunspaceId = 'x'; PSSourceJobInstanceId = 'y' }
            $actual = New-TestActual -Key 'Voorbeeld:a' -Field $field

            $finding = Get-TestFinding -Desired $desired -Actual $actual

            $finding.DesiredValue.PSObject.Properties.Name | Should -Be @('Status')
            $finding.ActualValue.PSObject.Properties.Name | Should -Be @('Status')
        }
    }

    Context 'de ernst' {
        BeforeEach {
            $actual = New-TestActual -Key 'Service:a' -Exists $false
        }

        It 'komt uit de tabel' {
            $desired = New-TestDesired -Key 'Service:a'

            (Get-TestFinding -Desired $desired -Actual $actual).Severity | Should -Be 'High'
        }

        It 'komt uit de configuratie als die er een opgeeft' {
            $desired = New-TestDesired -Key 'Service:a' -Properties @{ Severity = 'Critical' }

            (Get-TestFinding -Desired $desired -Actual $actual).Severity | Should -Be 'Critical'
        }

        It 'blijft Low als alles klopt, ook met een eigen ernst' {
            $desired = New-TestDesired -Key 'Service:a' -Properties @{ Severity = 'Critical' }

            $finding = Get-TestFinding -Desired $desired -Actual (New-TestActual -Key 'Service:a')

            $finding.Severity | Should -Be 'Low'
        }
    }

    Context 'lege gegevens' {
        It 'geeft niets bij een lege configuratie in Lenient' {
            Get-TestFinding -Actual (New-TestActual -Key 'Voorbeeld:extra') | Should -BeNullOrEmpty
        }

        It 'geeft niets als beide leeg zijn, ook in Strict' {
            Get-TestFinding -Extra @{ Comparison = @{ Voorbeeld = 'Strict' } } | Should -BeNullOrEmpty
        }

        It 'geeft Error en geen Missing als de server helemaal niet antwoordde' {
            $desired = New-TestDesired -Key 'Voorbeeld:a' -Properties @{ Status = 'Aan' }

            $finding = Get-TestFinding -Desired $desired

            $finding.State | Should -Be 'Error'
            $finding.Difference | Should -BeLike '*geen antwoord*'
        }
    }

    It 'vult alle velden van de bevinding in' {
        $desired = New-TestDesired -Key 'Voorbeeld:a' -Properties @{ Status = 'Aan' }
        $actual = New-TestActual -Key 'Voorbeeld:a' -Field @{ Status = 'Uit' }

        $finding = Get-TestFinding -Desired $desired -Actual $actual

        $finding.PSObject.Properties.Name | Should -Be @(
            'ComputerName', 'Type', 'Id', 'State', 'Severity', 'DesiredValue', 'ActualValue',
            'Difference', 'Protected', 'Timestamp'
        )
        $finding.ComputerName | Should -Be 'web1'
        $finding.DesiredValue.Status | Should -Be 'Aan'
        $finding.ActualValue.Status | Should -Be 'Uit'
        $finding.Timestamp | Should -BeOfType [datetime]
    }
}
