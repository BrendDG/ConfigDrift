BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    function Invoke-TestCorrection {
        param([hashtable]$Desired = @{ Name = 'Spooler'; Status = 'Running'; StartType = 'Automatic' }, [switch]$WhatIf)
        $finding = [pscustomobject]@{ Type = 'Service'; Id = $Desired.Name; DesiredValue = [pscustomobject]$Desired }
        $scopeParameters = @{ Finding = $finding; IsWhatIf = $WhatIf.IsPresent }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Finding, $IsWhatIf)
            Set-ConfigDriftServiceState -Finding $Finding -WhatIf:$IsWhatIf
        }
    }
}

Describe 'Set-ConfigDriftServiceState' {
    # Get-Service, Set-Service, Start-Service en Stop-Service zijn nagebootst: geen echte service verandert.
    BeforeEach {
        $script:current = [pscustomobject]@{ Name = 'Spooler'; Status = 'Stopped'; StartType = 'Disabled' }
        Mock -CommandName 'Get-Service' -ModuleName 'ConfigDrift' -MockWith { $script:current }
        Mock -CommandName 'Set-Service' -ModuleName 'ConfigDrift'
        Mock -CommandName 'Start-Service' -ModuleName 'ConfigDrift'
        Mock -CommandName 'Stop-Service' -ModuleName 'ConfigDrift'
    }

    It 'zet eerst het opstarttype en start dan de service' {
        $script:order = [System.Collections.Generic.List[string]]::new()
        Mock -CommandName 'Set-Service' -ModuleName 'ConfigDrift' -MockWith { $script:order.Add('opstarttype') }
        Mock -CommandName 'Start-Service' -ModuleName 'ConfigDrift' -MockWith { $script:order.Add('starten') }

        $result = Invoke-TestCorrection

        $result.Changed | Should -BeTrue
        $result.Error | Should -BeNullOrEmpty
        $script:order | Should -Be @('opstarttype', 'starten')
        Should -Invoke -CommandName 'Set-Service' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'Spooler' -and $StartupType -eq 'Automatic'
        }
    }

    It 'stopt een service die moet stoppen, zonder afhankelijke services mee te stoppen' {
        $script:current = [pscustomobject]@{ Name = 'Spooler'; Status = 'Running'; StartType = 'Disabled' }

        $result = Invoke-TestCorrection -Desired @{ Name = 'Spooler'; Status = 'Stopped'; StartType = 'Disabled' }

        $result.Changed | Should -BeTrue
        Should -Invoke -CommandName 'Stop-Service' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            -not $Force
        }
        Should -Invoke -CommandName 'Set-Service' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'wijzigt enkel het opstarttype als enkel dat afwijkt' {
        $script:current = [pscustomobject]@{ Name = 'Spooler'; Status = 'Running'; StartType = 'Manual' }

        $null = Invoke-TestCorrection

        Should -Invoke -CommandName 'Set-Service' -ModuleName 'ConfigDrift' -Times 1 -Exactly
        Should -Invoke -CommandName 'Start-Service' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'doet niets als alles al klopt' {
        $script:current = [pscustomobject]@{ Name = 'Spooler'; Status = 'Running'; StartType = 'Automatic' }

        $result = Invoke-TestCorrection

        $result.Changed | Should -BeFalse
        Should -Invoke -CommandName 'Set-Service' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        Should -Invoke -CommandName 'Start-Service' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'wijzigt niets met -WhatIf' {
        $result = Invoke-TestCorrection -WhatIf

        $result.Changed | Should -BeFalse
        Should -Invoke -CommandName 'Set-Service' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        Should -Invoke -CommandName 'Start-Service' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        Should -Invoke -CommandName 'Stop-Service' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'geeft een service die niet bestaat terug als mislukte correctie' {
        Mock -CommandName 'Get-Service' -ModuleName 'ConfigDrift'

        $result = Invoke-TestCorrection -Desired @{ Name = 'W3SVC'; Status = 'Running' }

        $result.Changed | Should -BeFalse
        $result.Error | Should -BeLike "*'W3SVC' bestaat niet*"
        Should -Invoke -CommandName 'Start-Service' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'geeft een mislukte start terug als data' {
        Mock -CommandName 'Start-Service' -ModuleName 'ConfigDrift' -MockWith { throw 'Service start niet' }

        $result = Invoke-TestCorrection

        $result.Changed | Should -BeTrue
        $result.Error | Should -Be 'Service start niet'
    }

    It 'weigert een status die niet ingesteld kan worden' {
        $result = Invoke-TestCorrection -Desired @{ Name = 'Spooler'; Status = 'Paused' }

        $result.Error | Should -BeLike '*enkel Running of Stopped*'
    }

    It 'weigert een bevinding zonder gewenste toestand' {
        $finding = [pscustomobject]@{ Type = 'Service'; Id = 'Extra'; DesiredValue = $null }

        $result = InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ Finding = $finding } -ScriptBlock {
            param($Finding)
            Set-ConfigDriftServiceState -Finding $Finding
        }

        $result.Error | Should -BeLike '*geen gewenste toestand*'
    }
}
