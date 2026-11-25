#  The portals that run on the server. Read by publish-server.ps1 (laptop) and the server scripts in deploy\server.
#  Folder = the folder under Runtime (the program) and Store (uploads, logos, keys); Service = the Windows service.
@{
  ACE  = @{ Name = 'Athena-CE';            Project = 'portal\AthenaCE.Portal\AthenaCE.Portal.csproj'; Exe = 'AthenaCE.Portal.exe'
            Port = 5222; Login = 'AppLogin_ACE'; AppName = 'AthenaCE'; EngineSchema = '';     Worker = $true }
  CFG  = @{ Name = 'Cash for Growth Club'; Project = 'cfgc\CFGC.Portal\CFGC.Portal.csproj';         Exe = 'CFGC.Portal.exe'
            Port = 5232; Login = 'AppLogin_CFG'; AppName = 'CFGC';     EngineSchema = '';     Worker = $true }
  CFGC = @{ Name = 'CFGC (new engine)';    Project = 'cfgc\CFGC.Portal\CFGC.Portal.csproj';         Exe = 'CFGC.Portal.exe'
            Port = 5242; Login = 'AppLogin_CFG'; AppName = 'CFGC';     EngineSchema = 'CFGC'; Worker = $false }
  QWS  = @{ Name = 'QwikWins';             Project = 'qws\QWS.Portal\QWS.Portal.csproj';             Exe = 'QWS.Portal.exe'
            Port = 5252; Login = 'AppLogin_QWS'; AppName = 'QwikWins'; EngineSchema = '';     Worker = $true }
}
