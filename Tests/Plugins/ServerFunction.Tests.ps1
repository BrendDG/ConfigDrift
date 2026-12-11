# Controleert voor ELKE plugin dat de functies die op de server draaien leesbaar zijn voor
# Windows PowerShell 5.1. Een ternary operator of ?? geeft daar een syntaxfout en valt hier op.
BeforeDiscovery {
    $pluginFolder = "$PSScriptRoot\..\..\ConfigDrift\Plugins"
    $serverFiles = @(
        Get-ChildItem -Path $pluginFolder -Recurse -File |
            Where-Object -Property Name -Match '^(Get|Set)-.*\.ps1$'
    )
}

Describe 'Serverfuncties van de plugins' {
    It 'vindt serverfuncties om te controleren' -ForEach @{ Count = $serverFiles.Count } {
        # Zonder deze test zou een fout pad alle controles hieronder stil overslaan.
        $Count | Should -BeGreaterThan 0
    }

    It '<_.Name> is geldige code voor Windows PowerShell 5.1' -ForEach $serverFiles {
        $command = '$errors = $null; ' +
            "`$null = [System.Management.Automation.Language.Parser]::ParseFile('$($_.FullName)', " +
            '[ref]$null, [ref]$errors); $errors.Count'

        powershell.exe -NoProfile -Command $command | Should -Be '0'
    }
}
