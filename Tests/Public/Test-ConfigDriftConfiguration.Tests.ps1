BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
    $fixtureFolder = Join-Path -Path $PSScriptRoot -ChildPath '..\Fixtures'

    # Logregels van deze tests horen niet in het echte logbestand.
    InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ LogPath = "$TestDrive\test.log" } -ScriptBlock {
        param($LogPath)
        Set-ConfigDriftLogSetting -Path $LogPath
    }
}

Describe 'Test-ConfigDriftConfiguration' {
    It 'vindt geen problemen in het geldige bestand' {
        Test-ConfigDriftConfiguration -Path "$fixtureFolder\geldig.psd1" | Should -BeNullOrEmpty
    }

    It 'vindt geen problemen in de voorbeeldconfiguratie van het lab' {
        $labPath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\Config\lab.psd1'

        Test-ConfigDriftConfiguration -Path $labPath | Should -BeNullOrEmpty
    }

    It 'meldt in fout-<File>.psd1 precies één probleem, met wat en waar' -ForEach @(
        @{ File = 'syntax'; Location = 'Bestand'; Text = 'geen geldig .psd1' }
        @{ File = 'verplicht-blok'; Location = 'Baseline'; Text = 'ontbreekt' }
        @{ File = 'onbekende-rol'; Location = 'Hosts[2]'; Text = "'file1' verwijst naar de rol 'PrintServer'" }
        @{ File = 'dubbele-server'; Location = 'Hosts[1]'; Text = "'web1' staat er meer dan één keer" }
        @{ File = 'type-in-baseline'; Location = 'Baseline.Sofware'; Text = "Onbekend type 'Sofware'" }
        @{ File = 'type-in-rol'; Location = 'Roles.WebServer.Servics'; Text = "Onbekend type 'Servics'" }
        @{ File = 'vergelijkingsmodus'; Location = 'Comparison.Firewall'; Text = "'Streng'" }
        @{ File = 'beschermde-sleutel'; Location = 'Protected[0]'; Text = 'verkeerd formaat' }
        @{ File = 'registersleutel'; Location = 'Protected[1]'; Text = "onbekend type 'HKLM'" }
        @{ File = 'dependson-sleutel'; Location = 'Roles.WebServer.Service[0].DependsOn'; Text = 'verkeerd formaat' }
    ) {
        $problems = @(Test-ConfigDriftConfiguration -Path "$fixtureFolder\fout-$File.psd1")

        $problems | Should -HaveCount 1
        $problems[0].Location | Should -Be $Location
        $problems[0].Message | Should -BeLike "*$Text*"
    }

    It 'stopt niet bij de eerste fout maar meldt ze alle drie' {
        $problems = @(Test-ConfigDriftConfiguration -Path "$fixtureFolder\fout-meerdere.psd1")

        $problems | Should -HaveCount 3
    }

    It 'meldt een onbestaand bestand zonder een fout te gooien' {
        $problems = @(Test-ConfigDriftConfiguration -Path "$TestDrive\bestaat-niet.psd1")

        $problems | Should -HaveCount 1
        $problems[0].Message | Should -BeLike '*bestaat niet*'
    }

    It 'meldt een bestand dat geen .psd1 is' {
        Set-Content -Path "$TestDrive\configuratie.txt" -Value '@{}'

        $problems = @(Test-ConfigDriftConfiguration -Path "$TestDrive\configuratie.txt")

        $problems | Should -HaveCount 1
        $problems[0].Message | Should -BeLike '*geen .psd1-bestand*'
    }

    It 'weigert een bestand met uitvoerbare code' {
        Set-Content -Path "$TestDrive\code.psd1" -Value '@{ Hosts = (Get-Process) }'

        $problems = @(Test-ConfigDriftConfiguration -Path "$TestDrive\code.psd1")

        $problems | Should -HaveCount 1
        $problems[0].Message | Should -BeLike '*geen geldig .psd1*'
    }
}
