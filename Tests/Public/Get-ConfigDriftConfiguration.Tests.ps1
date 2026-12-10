BeforeDiscovery {
    $faultyFiles = (Get-ChildItem -Path "$PSScriptRoot\..\Fixtures" -Filter 'fout-*.psd1').Name
}

BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
    $fixtureFolder = Join-Path -Path $PSScriptRoot -ChildPath '..\Fixtures'
    $logPath = "$TestDrive\test.log"

    InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ LogPath = $logPath } -ScriptBlock {
        param($LogPath)
        Set-ConfigDriftLogSetting -Path $LogPath
    }
}

Describe 'Get-ConfigDriftConfiguration' {
    Context 'met een geldig bestand' {
        BeforeAll {
            $configuration = Get-ConfigDriftConfiguration -Path "$fixtureFolder\geldig.psd1"
        }

        It 'geeft één object terug' {
            @($configuration) | Should -HaveCount 1
        }

        It 'geeft de servers met hun rollen terug' {
            $configuration.Hosts.Name | Should -Be @('web1', 'web2', 'file1')
            $configuration.Hosts[2].Roles | Should -Be @('FileServer')
        }

        It 'geeft de instellingen, modi en beschermde sleutels terug' {
            $configuration.Baseline.Software[0].RegistryName | Should -Be '7-Zip*'
            $configuration.Roles.WebServer.Service[0].Name | Should -Be 'W3SVC'
            $configuration.Comparison.Firewall | Should -Be 'Strict'
            $configuration.Protected | Should -HaveCount 2
        }

        It 'geeft het volledige pad terug' {
            $configuration.Path | Should -Be (Resolve-Path -Path "$fixtureFolder\geldig.psd1").ProviderPath
        }
    }

    It 'vult ontbrekende optionele onderdelen leeg in' {
        $content = "@{ Comparison = @{}; Baseline = @{}; Roles = @{}; Hosts = @(@{ Name = 'web1' }) }"
        Set-Content -Path "$TestDrive\minimaal.psd1" -Value $content

        $configuration = Get-ConfigDriftConfiguration -Path "$TestDrive\minimaal.psd1"

        $configuration.Meta | Should -BeOfType [hashtable]
        $configuration.Logging | Should -BeOfType [hashtable]
        $configuration.Protected | Should -HaveCount 0
        $configuration.Hosts[0].Roles | Should -HaveCount 0
    }

    It 'stopt bij <_> met een melding die elk probleem en zijn plaats noemt' -ForEach $faultyFiles {
        $path = Join-Path -Path $fixtureFolder -ChildPath $_
        $problems = @(Test-ConfigDriftConfiguration -Path $path)

        $thrown = { Get-ConfigDriftConfiguration -Path $path } | Should -Throw -PassThru

        $thrown.Exception.Message | Should -Match ([regex]::Escape($_))
        foreach ($problem in $problems) {
            $thrown.Exception.Message | Should -Match ([regex]::Escape($problem.Location))
            $thrown.Exception.Message | Should -Match ([regex]::Escape($problem.Message))
        }
    }

    It 'stopt bij een onbestaand bestand, ook met -ErrorAction Stop' {
        { Get-ConfigDriftConfiguration -Path "$TestDrive\bestaat-niet.psd1" -ErrorAction Stop } |
            Should -Throw -ExpectedMessage '*bestaat niet*'
    }

    It 'schrijft de fout ook naar het logbestand' {
        { Get-ConfigDriftConfiguration -Path "$fixtureFolder\fout-onbekende-rol.psd1" } | Should -Throw

        Get-Content -Path $logPath -Raw | Should -Match '\[Error\].*ongeldig'
    }
}
