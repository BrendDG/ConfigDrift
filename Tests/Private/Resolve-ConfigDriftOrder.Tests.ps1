BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Maakt een bevinding per sleutel. Het type is verzonnen: de functie kent geen plugins.
    function New-TestFinding {
        param([string[]]$Key, [string]$ComputerName = 'web1')
        foreach ($singleKey in $Key) {
            $type, $id = $singleKey -split ':', 2
            [pscustomobject]@{ ComputerName = $ComputerName; Type = $type; Id = $id; State = 'Missing' }
        }
    }

    function Resolve-TestOrder {
        param([object[]]$Finding = @(), [hashtable]$DependsOn = @{})
        $scopeParameters = @{ Finding = $Finding; DependsOn = $DependsOn }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Finding, $DependsOn)
            Resolve-ConfigDriftOrder -Finding $Finding -DependsOn $DependsOn
        }
    }

    # De volgorde als lijst sleutels, om makkelijk te vergelijken.
    function Get-TestOrder {
        param([object[]]$Finding = @(), [hashtable]$DependsOn = @{})
        foreach ($ordered in (Resolve-TestOrder -Finding $Finding -DependsOn $DependsOn)) {
            '{0}:{1}' -f $ordered.Type, $ordered.Id
        }
    }
}

Describe 'Resolve-ConfigDriftOrder' {
    BeforeEach {
        Mock -CommandName 'Write-ConfigDriftLog' -ModuleName 'ConfigDrift'
    }

    Context 'de zeven gevallen uit PLAN.md' {
        It '1. geeft niets terug voor een lege lijst' {
            Resolve-TestOrder | Should -BeNullOrEmpty
        }

        It '2. geeft één instelling zonder afhankelijkheden gewoon terug' {
            $finding = New-TestFinding -Key 'Voorbeeld:a'

            $order = @(Get-TestOrder -Finding $finding -DependsOn @{ 'Voorbeeld:a' = @() })

            $order | Should -Be @('Voorbeeld:a')
        }

        It '3. zet een rechte keten van drie in de juiste volgorde, ook als ze verkeerd binnenkomt' {
            # c hangt af van b, b hangt af van a.
            $dependsOn = @{
                'Voorbeeld:a' = @(); 'Voorbeeld:b' = @('Voorbeeld:a'); 'Voorbeeld:c' = @('Voorbeeld:b')
            }
            $findings = New-TestFinding -Key 'Voorbeeld:c', 'Voorbeeld:a', 'Voorbeeld:b'

            $order = Get-TestOrder -Finding $findings -DependsOn $dependsOn

            $order | Should -Be @('Voorbeeld:a', 'Voorbeeld:b', 'Voorbeeld:c')
        }

        It '4. respecteert in twee onafhankelijke ketens elk de eigen volgorde' {
            # Keten 1: a2 na a1. Keten 2: b3 na b2 na b1.
            $dependsOn = @{
                'Voorbeeld:a1' = @(); 'Voorbeeld:a2' = @('Voorbeeld:a1')
                'Voorbeeld:b1' = @(); 'Voorbeeld:b2' = @('Voorbeeld:b1'); 'Voorbeeld:b3' = @('Voorbeeld:b2')
            }
            $keys = 'Voorbeeld:b3', 'Voorbeeld:a2', 'Voorbeeld:b2', 'Voorbeeld:a1', 'Voorbeeld:b1'
            $findings = New-TestFinding -Key $keys

            $order = @(Get-TestOrder -Finding $findings -DependsOn $dependsOn)

            $order | Should -HaveCount 5
            $order.IndexOf('Voorbeeld:a1') | Should -BeLessThan $order.IndexOf('Voorbeeld:a2')
            $order.IndexOf('Voorbeeld:b1') | Should -BeLessThan $order.IndexOf('Voorbeeld:b2')
            $order.IndexOf('Voorbeeld:b2') | Should -BeLessThan $order.IndexOf('Voorbeeld:b3')
        }

        It '5. stopt bij een kring van twee, met beide sleutels in de melding' {
            $dependsOn = @{ 'Voorbeeld:a' = @('Voorbeeld:b'); 'Voorbeeld:b' = @('Voorbeeld:a') }
            $findings = New-TestFinding -Key 'Voorbeeld:a', 'Voorbeeld:b'

            { Resolve-TestOrder -Finding $findings -DependsOn $dependsOn } |
                Should -Throw -ExpectedMessage '*Kring*Voorbeeld:a -> Voorbeeld:b -> Voorbeeld:a*'
        }

        It '6. stopt bij een kring van drie, met alle drie de sleutels in de melding' {
            $dependsOn = @{
                'Voorbeeld:a' = @('Voorbeeld:c'); 'Voorbeeld:b' = @('Voorbeeld:a'); 'Voorbeeld:c' = @('Voorbeeld:b')
            }
            $findings = New-TestFinding -Key 'Voorbeeld:a', 'Voorbeeld:b', 'Voorbeeld:c'

            $thrown = { Resolve-TestOrder -Finding $findings -DependsOn $dependsOn } | Should -Throw -PassThru

            $thrown.Exception.Message | Should -BeLike '*Voorbeeld:a -> Voorbeeld:c -> Voorbeeld:b -> Voorbeeld:a*'
        }

        It '7. stopt bij een verwijzing naar een sleutel die niet bestaat, en zegt welke en vanwaar' {
            $dependsOn = @{ 'Software:git' = @('Software:7zp') }

            $expected = "'Software:git' hangt af van 'Software:7zp', maar die instelling bestaat niet*"
            { Resolve-TestOrder -Finding (New-TestFinding -Key 'Software:git') -DependsOn $dependsOn } |
                Should -Throw -ExpectedMessage $expected
        }
    }

    Context 'meer gedrag' {
        It 'wacht niet op een instelling die al in orde is' {
            # git hangt af van 7zip, maar 7zip is in orde en heeft dus geen bevinding.
            $dependsOn = @{ 'Software:7zip' = @(); 'Software:git' = @('Software:7zip') }

            $order = Get-TestOrder -Finding (New-TestFinding -Key 'Software:git') -DependsOn $dependsOn

            $order | Should -Be 'Software:git'
        }

        It 'houdt de oorspronkelijke volgorde aan voor wat niet van elkaar afhangt' {
            $findings = New-TestFinding -Key 'Voorbeeld:c', 'Voorbeeld:a', 'Voorbeeld:b'

            Get-TestOrder -Finding $findings | Should -Be @('Voorbeeld:c', 'Voorbeeld:a', 'Voorbeeld:b')
        }

        It 'splitst op de eerste dubbele punt, zodat registersleutels werken' {
            $registryKey = 'Registry:HKLM:\SOFTWARE\Contoso\Environment'
            $dependsOn = @{ $registryKey = @(); 'Service:W32Time' = @($registryKey) }
            $findings = New-TestFinding -Key 'Service:W32Time', $registryKey

            Get-TestOrder -Finding $findings -DependsOn $dependsOn | Should -Be @($registryKey, 'Service:W32Time')
        }

        It 'let niet op hoofdletters in de sleutels' {
            $dependsOn = @{ 'Voorbeeld:A' = @(); 'Voorbeeld:B' = @('voorbeeld:a') }
            $findings = New-TestFinding -Key 'Voorbeeld:B', 'Voorbeeld:A'

            Get-TestOrder -Finding $findings -DependsOn $dependsOn | Should -Be @('Voorbeeld:A', 'Voorbeeld:B')
        }

        It 'noemt in de kring enkel de kring, en apart wat erdoor geblokkeerd is' {
            # a en b wachten op elkaar; c wacht op a en is dus ook geblokkeerd, maar zit niet in de kring.
            $dependsOn = @{
                'Voorbeeld:a' = @('Voorbeeld:b'); 'Voorbeeld:b' = @('Voorbeeld:a'); 'Voorbeeld:c' = @('Voorbeeld:a')
            }
            $findings = New-TestFinding -Key 'Voorbeeld:c', 'Voorbeeld:a', 'Voorbeeld:b'

            $thrown = { Resolve-TestOrder -Finding $findings -DependsOn $dependsOn } | Should -Throw -PassThru

            $thrown.Exception.Message | Should -BeLike '*Voorbeeld:a -> Voorbeeld:b -> Voorbeeld:a.*'
            $thrown.Exception.Message | Should -BeLike '*Daardoor ook geblokkeerd: Voorbeeld:c.'
        }

        It 'logt een kring als waarschuwing, zoals het voorstel vraagt' {
            $dependsOn = @{ 'Voorbeeld:a' = @('Voorbeeld:b'); 'Voorbeeld:b' = @('Voorbeeld:a') }

            $findings = New-TestFinding -Key 'Voorbeeld:a', 'Voorbeeld:b'

            { Resolve-TestOrder -Finding $findings -DependsOn $dependsOn } | Should -Throw

            $logFilter = { $Level -eq 'Warning' -and $Message -like '*Kring*' }
            $logParameters = @{ CommandName = 'Write-ConfigDriftLog'; ModuleName = 'ConfigDrift' }
            Should -Invoke @logParameters -Times 1 -Exactly -ParameterFilter $logFilter
        }

        It 'weigert een afhankelijkheid die geen sleutel van de vorm Type:Id is' {
            $dependsOn = @{ 'Software:git' = @('7zip') }

            { Resolve-TestOrder -Finding (New-TestFinding -Key 'Software:git') -DependsOn $dependsOn } |
                Should -Throw -ExpectedMessage "*'7zip'*geen sleutel van de vorm Type:Id*"
        }

        It 'weigert bevindingen van meer dan één server' {
            $findings = @(
                New-TestFinding -Key 'Voorbeeld:a' -ComputerName 'web1'
                New-TestFinding -Key 'Voorbeeld:a' -ComputerName 'web2'
            )

            { Resolve-TestOrder -Finding $findings } | Should -Throw -ExpectedMessage '*per server*web1, web2*'
        }

        It 'geeft de bevindingen zelf terug, ongewijzigd' {
            $finding = New-TestFinding -Key 'Voorbeeld:a'

            $ordered = Resolve-TestOrder -Finding $finding

            $ordered.PSObject.Properties.Name | Should -Be @('ComputerName', 'Type', 'Id', 'State')
            $ordered.State | Should -Be 'Missing'
        }
    }
}
