BeforeAll {
    $moduleFolder = (Resolve-Path -Path "$PSScriptRoot\..\..\ConfigDrift").ProviderPath
    Import-Module -Name $moduleFolder -Force

    # Maakt een kopie van de module met een extra plugin, en importeert die in een apart proces,
    # zodat de echte module in deze testsessie ongemoeid blijft.
    function Invoke-TestImport {
        param([string]$Type, [string[]]$Verb)

        $copyRoot = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().Guid)
        $null = New-Item -Path $copyRoot -ItemType Directory
        Copy-Item -Path $moduleFolder -Destination $copyRoot -Recurse
        $pluginFolder = Join-Path -Path $copyRoot -ChildPath "ConfigDrift\Plugins\$Type"
        $null = New-Item -Path $pluginFolder -ItemType Directory -Force
        foreach ($singleVerb in $Verb) {
            $functionName = "$singleVerb-ConfigDrift${Type}State"
            $content = "function $functionName { [CmdletBinding()] param() }"
            Set-Content -Path "$pluginFolder\$functionName.ps1" -Value $content
        }

        $command = "try { Import-Module '$copyRoot\ConfigDrift' -ErrorAction Stop; " +
            "& (Get-Module -Name ConfigDrift) { (Get-ConfigDriftPlugin).Type -join ',' } } " +
            "catch { 'FOUT: ' + `$_.Exception.Message }"
        pwsh -NoProfile -Command $command
    }
}

Describe 'Get-ConfigDriftPlugin' {
    It 'vindt de registerplugin met haar drie functies' {
        $plugin = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Get-ConfigDriftPlugin | Where-Object -Property Type -EQ 'Registry'
        }

        $plugin | Should -Not -BeNullOrEmpty
        $plugin.GetFunction | Should -Be 'Get-ConfigDriftRegistryState'
        $plugin.TestFunction | Should -Be 'Test-ConfigDriftRegistryState'
        $plugin.SetFunction | Should -Be 'Set-ConfigDriftRegistryState'
    }

    It 'vindt de optionele vierde functie van de softwareplugin, en laat ze leeg bij de registerplugin' {
        $plugins = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock { Get-ConfigDriftPlugin }

        ($plugins | Where-Object -Property Type -EQ 'Software').InitializeFunction |
            Should -Be 'Initialize-ConfigDriftSoftwareState'
        ($plugins | Where-Object -Property Type -EQ 'Registry').InitializeFunction | Should -BeNullOrEmpty
    }

    It 'zegt per plugin of ze een momentopname kan terugzetten' {
        $plugins = InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock { Get-ConfigDriftPlugin }

        ($plugins | Where-Object -Property Type -EQ 'Registry').RestoreFunction |
            Should -Be 'Get-ConfigDriftRegistryRestoreLimit'
        ($plugins | Where-Object -Property Type -EQ 'Service').RestoreFunction | Should -BeNullOrEmpty
    }

    It 'slaat een map zonder .ps1-bestanden over' {
        $null = New-Item -Path "$TestDrive\leeg\Nieuw" -ItemType Directory -Force

        $plugins = InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ Path = "$TestDrive\leeg" } -ScriptBlock {
            param($Path)
            Get-ConfigDriftPlugin -Path $Path
        }

        $plugins | Should -BeNullOrEmpty
    }

    It 'exporteert de functies van een plugin niet naar de gebruiker' {
        (Get-Command -Module 'ConfigDrift').Name | Should -Not -Contain 'Get-ConfigDriftRegistryState'
    }

    It 'vindt een nieuwe plugin door enkel een map toe te voegen' {
        $types = Invoke-TestImport -Type 'Nieuw' -Verb 'Get', 'Test', 'Set'

        $types -split ',' | Should -Contain 'Nieuw'
    }

    It 'laat het importeren mislukken als <Missing>-ConfigDriftNieuwState ontbreekt' -ForEach @(
        @{ Missing = 'Get'; Present = @('Test', 'Set') }
        @{ Missing = 'Test'; Present = @('Get', 'Set') }
        @{ Missing = 'Set'; Present = @('Get', 'Test') }
    ) {
        $output = Invoke-TestImport -Type 'Nieuw' -Verb $Present

        $output | Should -BeLike "FOUT: *'Nieuw'*onvolledig*Ontbreekt: $Missing-ConfigDriftNieuwState."
    }
}
