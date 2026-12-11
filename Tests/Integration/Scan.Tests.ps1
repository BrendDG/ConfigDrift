# Integratietest: scant het echte lab. Draait enkel met ./build.ps1 -Task IntegrationTest, nooit in CI.
# De drie VM's moeten aanstaan. Er wordt enkel gelezen, niets gewijzigd.
Describe 'Scan van het lab' -Tag 'Integration' {
    BeforeAll {
        $repoFolder = Join-Path -Path $PSScriptRoot -ChildPath '..\..'
        Import-Module -Name (Join-Path -Path $repoFolder -ChildPath 'ConfigDrift') -Force

        $credential = Get-Credential -UserName 'Administrator' -Message 'Beheerderswachtwoord van de labservers'
        $scanParameters = @{
            Path       = Join-Path -Path $repoFolder -ChildPath 'Config\lab.psd1'
            Credential = $credential
        }
        $findings = (Get-ConfigDriftReport @scanParameters).Findings
    }

    It 'bereikt <_>' -ForEach 'web1', 'web2', 'file1' {
        $ofComputer = @($findings | Where-Object -Property ComputerName -EQ $_)

        $ofComputer.Count | Should -BeGreaterThan 0
        $ofComputer.Difference | Should -Not -BeLike '*Geen verbinding*'
    }

    It 'leest het register op elke server' {
        $registryFindings = @($findings | Where-Object -Property Type -EQ 'Registry')

        $registryFindings.Count | Should -BeGreaterThan 0
        $registryFindings.State | Should -Not -Contain 'Error'
    }

    It 'laat geen sessies openstaan' {
        Get-PSSession | Should -BeNullOrEmpty
    }
}
