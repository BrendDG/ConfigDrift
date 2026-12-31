BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Module ConfigDrift' {
    It 'exporteert enkel de vijf afgesproken publieke functies' {
        $allowed = @(
            'Get-ConfigDriftConfiguration', 'Test-ConfigDriftConfiguration',
            'Get-ConfigDriftReport', 'Repair-ConfigDrift', 'Restore-ConfigDrift'
        )

        $exported = (Get-Command -Module 'ConfigDrift').Name

        $exported | Should -Not -BeNullOrEmpty
        $exported | Where-Object -FilterScript { $_ -notin $allowed } | Should -BeNullOrEmpty
    }
}
