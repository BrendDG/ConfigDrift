# FOUT: drie fouten tegelijk
@{
    Comparison = @{ Service = 'Lenient'; Registry = 'Lenient'; Firewall = 'Streng'; Software = 'Strict' }
    Protected = @('Firewall:WINRM-HTTP-In-TCP', 'Registry:HKLM:\SOFTWARE\Contoso\Environment')
    Hosts = @(
        @{ Name = 'web1'; Roles = @('WebServer') }
        @{ Name = 'web1'; Roles = @('WebServer') }
        @{ Name = 'file1'; Roles = @('FileServer') }
    )
    Baseline = @{
        Software = @(
            @{ Name = '7zip'; RegistryName = '7-Zip*' }
        )
    }
    Roles = @{
        WebServer = @{
            Service = @(
                @{ Name = 'W3SVC'; Status = 'Running'; DependsOn = @('7zip') }
            )
        }
        FileServer = @{
            Service = @(
                @{ Name = 'LanmanServer'; Status = 'Running' }
            )
        }
    }
}
