@{
    # Het bestand met de code; dat laadt de functies uit Private/ en Public/.
    RootModule        = 'ConfigDrift.psm1'

    ModuleVersion     = '0.1.0'

    # Unieke identiteit van de module, verandert nooit.
    GUID              = '1a16ed46-f25b-4ffa-bd79-1b805870265b'

    Author            = 'Brend De Greef'
    Copyright         = '(c) 2026 Brend De Greef'

    Description       = 'Spoort configuratiedrift op Windows-servers op en zet ze recht.'

    PowerShellVersion = '7.0'

    # '*' betekent: het manifest beperkt niets, ConfigDrift.psm1 beslist wat er
    # geëxporteerd wordt. Zo staat er nergens een vaste lijst die bijgehouden moet worden.
    FunctionsToExport = '*'

    # De module levert enkel functies: geen cmdlets, variabelen of aliassen.
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
