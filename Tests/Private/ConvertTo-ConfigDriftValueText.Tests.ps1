BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    function ConvertTo-TestText {
        param([object]$Value)
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ Value = $Value } -ScriptBlock {
            param($Value)
            ConvertTo-ConfigDriftValueText -Value $Value
        }
    }
}

Describe 'ConvertTo-ConfigDriftValueText' {
    It 'geeft <Expected> voor <Case>' -ForEach @(
        @{ Case = 'niets'; Value = $null; Expected = 'null' }
        @{ Case = 'een lege tekst'; Value = ''; Expected = '""' }
        @{ Case = 'een tekst'; Value = 'Prod'; Expected = '"Prod"' }
        @{ Case = 'een getal'; Value = 1; Expected = '1' }
        @{ Case = 'hetzelfde getal als tekst'; Value = '1'; Expected = '"1"' }
        @{ Case = 'een lijst'; Value = @('a', 'b'); Expected = '["a","b"]' }
        @{ Case = 'een lijst met één element'; Value = @('a'); Expected = '["a"]' }
    ) {
        ConvertTo-TestText -Value $Value | Should -Be $Expected
    }

    It 'houdt alles op één regel, ook als de waarde regeleinden bevat' {
        ConvertTo-TestText -Value "een`r`ntwee" | Should -Not -Match "`n"
    }

    It 'bewaart een registerwaarde met haar type, en is terug te lezen' {
        $value = [pscustomobject]@{
            Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Lijst'; Value = @('a', 'b'); ValueType = 'MultiString'
        }

        $restored = ConvertTo-TestText -Value $value | ConvertFrom-Json

        $restored.Path | Should -Be 'HKLM:\SOFTWARE\Contoso'
        $restored.Value | Should -Be @('a', 'b')
        $restored.ValueType | Should -Be 'MultiString'
    }

    Context 'geheimen' {
        It 'verbergt <Case>' -ForEach @(
            @{ Case = 'een registerwaarde met de naam DefaultPassword'
                Value = [pscustomobject]@{ Name = 'DefaultPassword'; Value = 'Hallo123' }
            }
            @{ Case = 'een waarde in een sleutel met de naam Secrets'
                Value = [pscustomobject]@{ Path = 'HKLM:\SOFTWARE\App\Secrets\'; Name = 'db'; Value = 'Hallo123' }
            }
            @{ Case = 'een veld met de naam ApiKey'; Value = [pscustomobject]@{ ApiKey = 'Hallo123' } }
            @{ Case = 'een hashtable'; Value = @{ Name = 'Token'; Value = 'Hallo123' } }
            @{ Case = 'een wachtwoord in een verbindingstekst'
                Value = [pscustomobject]@{ Name = 'Db'; Value = 'Server=db;Password=Hallo123' }
            }
            @{ Case = 'een losse tekst met een wachtwoord'; Value = 'pwd: Hallo123' }
        ) {
            $text = ConvertTo-TestText -Value $Value

            $text | Should -BeLike '*verborgen*'
            $text | Should -Not -Match 'Hallo123'
        }

        It 'verbergt een credentialobject' {
            $credential = [pscredential]::new('Hallo123', [securestring]::new())

            ConvertTo-TestText -Value $credential | Should -Be '"***verborgen***"'
        }

        It 'verbergt de andere velden niet, zodat duidelijk blijft welke instelling het was' {
            $value = [pscustomobject]@{ Name = 'DefaultPassword'; Value = 'Hallo123'; ValueType = 'String' }

            $restored = ConvertTo-TestText -Value $value | ConvertFrom-Json

            $restored.Name | Should -Be 'DefaultPassword'
            $restored.ValueType | Should -Be 'String'
        }

        It 'verbergt een getal niet: DisablePasswordChange = 0 is een schakelaar, geen wachtwoord' {
            $value = [pscustomobject]@{ Name = 'DisablePasswordChange'; Value = 0 }

            ConvertTo-TestText -Value $value | Should -Be '{"Name":"DisablePasswordChange","Value":0}'
        }
    }
}
