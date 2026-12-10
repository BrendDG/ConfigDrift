# FOUT: web1 staat er twee keer in
@{
    Comparison = @{ Service = 'Lenient'; Registry = 'Lenient'; Firewall = 'Strict'; Software = 'Strict' }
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
                @{ Name = 'W3SVC'; Status = 'Running'; DependsOn = @('Software:7zip') }
            )
        }
        FileServer = @{
            Service = @(
                @{ Name = 'LanmanServer'; Status = 'Running' }
            )
        }
    }
}
