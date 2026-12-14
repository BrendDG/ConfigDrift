BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Een lege stand-in voor choco.exe, zodat Pester ze kan nabootsen. Zo wordt er nooit echt
    # iets geïnstalleerd, ook niet op een machine waar Chocolatey wel staat.
    function global:choco { }

    function Invoke-TestCorrection {
        param([string]$Id = '7zip', [object]$Desired, [bool]$Protected = $false, [switch]$WhatIf)
        $finding = [pscustomobject]@{
            Type = 'Software'; Id = $Id; Protected = $Protected
            DesiredValue = if ($Desired) { [pscustomobject]$Desired } else { $null }
        }
        $scopeParameters = @{ Finding = $finding; IsWhatIf = $WhatIf.IsPresent }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Finding, $IsWhatIf)
            Set-ConfigDriftSoftwareState -Finding $Finding -WhatIf:$IsWhatIf
        }
    }

    $sevenZip = @{ Name = '7zip'; RegistryName = '7-Zip*'; Version = '26.6.0' }
}

AfterAll {
    Remove-Item -Path 'Function:\choco'
}

Describe 'Set-ConfigDriftSoftwareState' {
    BeforeEach {
        Mock -CommandName 'choco' -ModuleName 'ConfigDrift' -MockWith {
            $global:LASTEXITCODE = 0
            'Chocolatey upgraded 1/1 packages.'
        }
        Mock -CommandName 'Test-Path' -ModuleName 'ConfigDrift' -MockWith { $true }
    }

    It 'installeert of werkt bij naar de gewenste versie' {
        $result = Invoke-TestCorrection -Desired $sevenZip

        $result.Changed | Should -BeTrue
        $result.Error | Should -BeNullOrEmpty
        Should -Invoke -CommandName 'choco' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            ($args -join ' ') -eq 'upgrade 7zip --yes --no-progress --limit-output --version 26.6.0 --allow-downgrade'
        }
    }

    It 'installeert zonder versie als de configuratie er geen opgeeft' {
        $null = Invoke-TestCorrection -Desired @{ Name = 'git'; RegistryName = 'Git' }

        Should -Invoke -CommandName 'choco' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            ($args -join ' ') -eq 'upgrade git --yes --no-progress --limit-output'
        }
    }

    It 'verwijdert een onverwacht pakket dat Chocolatey beheert' {
        $result = Invoke-TestCorrection -Id 'notepadplusplus' -Desired $null

        $result.Changed | Should -BeTrue
        Should -Invoke -CommandName 'choco' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            $args[0] -eq 'uninstall' -and $args[1] -eq 'notepadplusplus'
        }
    }

    It 'verwijdert geen met de hand geïnstalleerde software, maar meldt dat' {
        Mock -CommandName 'Test-Path' -ModuleName 'ConfigDrift' -MockWith { $false } -ParameterFilter {
            $LiteralPath -like '*\lib\*'
        }

        $result = Invoke-TestCorrection -Id 'Notepad++ (32-bit x86)' -Desired $null

        $result.Changed | Should -BeFalse
        $result.Error | Should -BeLike '*niet via Chocolatey geïnstalleerd*'
        Should -Invoke -CommandName 'choco' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'weigert een beschermd pakket, met de reden in de uitvoer, en installeert niets' {
        $result = Invoke-TestCorrection -Desired $sevenZip -Protected $true

        $result.Changed | Should -BeFalse
        $result.Error | Should -BeLike "Overgeslagen*'7zip' is beschermd*"
        Should -Invoke -CommandName 'choco' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'installeert of verwijdert niets met -WhatIf, bij <Case>' -ForEach @(
        @{ Case = 'een ontbrekend pakket'; Id = '7zip'; WithDesired = $true }
        @{ Case = 'een onverwacht pakket'; Id = 'notepadplusplus'; WithDesired = $false }
    ) {
        $desired = if ($WithDesired) { $sevenZip } else { $null }

        $result = Invoke-TestCorrection -Id $Id -Desired $desired -WhatIf

        $result.Changed | Should -BeFalse
        Should -Invoke -CommandName 'choco' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'geeft een mislukte installatie terug als data, met de foutcode' {
        Mock -CommandName 'choco' -ModuleName 'ConfigDrift' -MockWith {
            $global:LASTEXITCODE = 1
            'Chocolatey installed 0/1 packages. 1 packages failed.'
        }

        $result = Invoke-TestCorrection -Desired $sevenZip

        $result.Changed | Should -BeFalse
        $result.Error | Should -BeLike '*foutcode 1*failed*'
    }

    It 'aanvaardt foutcode 3010: gelukt, maar de server moet herstarten' {
        Mock -CommandName 'choco' -ModuleName 'ConfigDrift' -MockWith { $global:LASTEXITCODE = 3010 }

        (Invoke-TestCorrection -Desired $sevenZip).Changed | Should -BeTrue
    }
}
