BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Write-ConfigDriftLog' {
    BeforeEach {
        # Elke test logt naar een eigen, nog onbestaande map in de tijdelijke testschijf.
        $logFolder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
        $logPath = Join-Path -Path $logFolder -ChildPath 'configdrift.log'
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ LogPath = $logPath } -ScriptBlock {
            param($LogPath)
            Set-ConfigDriftLogSetting -Path $LogPath -MinimumLevel 'Info'
        }
    }

    It 'schrijft een Info-regel weg met tijdstempel en niveau' {
        InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Write-ConfigDriftLog -Message 'Scan gestart voor web1'
        }

        $logLines = @(Get-Content -LiteralPath $logPath)
        $logLines | Should -HaveCount 1
        $logLines[0] | Should -Match '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} \[Info\] Scan gestart voor web1$'
    }

    It 'gebruikt Info als standaardniveau' {
        InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Write-ConfigDriftLog -Message 'Zonder niveau'
        }

        @(Get-Content -LiteralPath $logPath)[0] | Should -Match '\[Info\] Zonder niveau$'
    }

    It 'schrijft een Warning en een Error weg' {
        InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Write-ConfigDriftLog -Message 'web2 reageert traag' -Level 'Warning' -WarningAction SilentlyContinue
            Write-ConfigDriftLog -Message 'file1 onbereikbaar' -Level 'Error' -ErrorAction SilentlyContinue
        }

        $logLines = @(Get-Content -LiteralPath $logPath)
        $logLines | Should -HaveCount 2
        $logLines[0] | Should -Match '\[Warning\] web2 reageert traag$'
        $logLines[1] | Should -Match '\[Error\] file1 onbereikbaar$'
    }

    It 'schrijft een boodschap onder het minimumniveau niet weg' {
        InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Set-ConfigDriftLogSetting -MinimumLevel 'Warning'
            Write-ConfigDriftLog -Message 'Dit is maar info' -Level 'Info'
            Write-ConfigDriftLog -Message 'Dit is een waarschuwing' -Level 'Warning' -WarningAction SilentlyContinue
        }

        $logLines = @(Get-Content -LiteralPath $logPath)
        $logLines | Should -HaveCount 1
        $logLines[0] | Should -Match 'Dit is een waarschuwing$'
    }

    It 'schrijft met -Force een boodschap onder het minimumniveau toch weg' {
        InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Set-ConfigDriftLogSetting -MinimumLevel 'Error'
            Write-ConfigDriftLog -Message 'Mag nooit ontbreken' -Level 'Info' -Force
        }

        @(Get-Content -LiteralPath $logPath)[0] | Should -Match '\[Info\] Mag nooit ontbreken$'
    }

    It 'maakt de map van het logpad aan als ze nog niet bestaat' {
        Test-Path -LiteralPath $logFolder | Should -BeFalse

        InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Write-ConfigDriftLog -Message 'Eerste regel'
        }

        Test-Path -LiteralPath $logFolder -PathType Container | Should -BeTrue
        Test-Path -LiteralPath $logPath -PathType Leaf | Should -BeTrue
    }

    It 'gooit geen fout naar de aanroeper als het pad onschrijfbaar is' {
        # Een gewoon bestand op de plaats waar een map moet komen: de map aanmaken mislukt altijd.
        $blockingFile = Join-Path -Path $TestDrive -ChildPath 'geen-map.txt'
        Set-Content -LiteralPath $blockingFile -Value 'blokkeert'
        $unwritablePath = Join-Path -Path $blockingFile -ChildPath 'logs\configdrift.log'

        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ UnwritablePath = $unwritablePath } -ScriptBlock {
            param($UnwritablePath)
            Set-ConfigDriftLogSetting -Path $UnwritablePath

            { Write-ConfigDriftLog -Message 'Gaat niet lukken' -ErrorAction Stop -WarningAction SilentlyContinue } |
                Should -Not -Throw
        }
    }

    It 'meldt een onschrijfbaar pad met een waarschuwing' {
        $blockingFile = Join-Path -Path $TestDrive -ChildPath 'ook-geen-map.txt'
        Set-Content -LiteralPath $blockingFile -Value 'blokkeert'
        $unwritablePath = Join-Path -Path $blockingFile -ChildPath 'configdrift.log'

        $scopeParameters = @{ UnwritablePath = $unwritablePath }
        $warnings = InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($UnwritablePath)
            Set-ConfigDriftLogSetting -Path $UnwritablePath
            $logParameters = @{
                Message         = 'Gaat niet lukken'
                WarningAction   = 'SilentlyContinue'
                WarningVariable = 'logWarnings'
            }
            Write-ConfigDriftLog @logParameters
            $logWarnings
        }

        $warnings | Should -HaveCount 1
        "$($warnings[0])" | Should -Match 'Kan niet naar het logbestand'
    }

    It 'stuurt Info naar de Verbose-stream' {
        $verboseRecords = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Write-ConfigDriftLog -Message 'Zichtbaar met -Verbose' -Verbose 4>&1
        }

        $verboseRecords | Should -HaveCount 1
        $verboseRecords[0].Message | Should -Be 'Zichtbaar met -Verbose'
    }

    It 'stuurt Warning naar de Warning-stream' {
        $warningRecords = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Write-ConfigDriftLog -Message 'Let op' -Level 'Warning' 3>&1
        }

        $warningRecords | Should -HaveCount 1
        $warningRecords[0].Message | Should -Be 'Let op'
    }

    It 'stuurt Error naar de Error-stream zonder af te breken' {
        $errorRecords = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            $logParameters = @{
                Message       = 'Mislukt'
                Level         = 'Error'
                ErrorAction   = 'SilentlyContinue'
                ErrorVariable = 'logErrors'
            }
            Write-ConfigDriftLog @logParameters
            $logErrors
        }

        $errorRecords | Should -HaveCount 1
        $errorRecords[0].Exception.Message | Should -Be 'Mislukt'
    }
}
