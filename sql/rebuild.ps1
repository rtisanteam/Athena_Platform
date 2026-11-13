<#
.SYNOPSIS
  Applies every AthenaCE script, in dependency order, to the ACE schema or to a premium client's schema.
  Stops at the first failure.

.DESCRIPTION
  -Schema ACE (default) builds on the base ACE schema that already exists. Every script is safe to re-run.

  -Schema <S> (premium client, e.g. ACE_RVER) builds a complete, stand-alone copy in schema <S>:
      00  clone the base structure, System settings, CodeStore templates and MasterTriggers from ACE
          (the schema is created first if it does not exist, owned by AppLogin_ACE; the login needs CREATE SCHEMA,
           granted once per server by an administrator with admin\grant_create_schema.sql)
      01-29 then 02, exactly as for ACE - each script is rewritten on the fly: object references ACE.x become <S>.x
          and 'ACE' literals become '<S>'. Session keys (N'ACE.OrgID' ...) are deliberately left unchanged.
          The rewritten copies are kept in logs\<S>\ for inspection.
      -PremiumOrgName / -PremiumOrgCode create the client organisation in <S> and register it in the ACE directory
          (ACE.Directory_Register), so its company code routes sign-in to <S>.
      -IncludeClients runs clients\<S>\*.sql (if the folder exists); -IncludeDemo applies to ACE only.

    01  plain-English column, workflow keys, catalog description
    03  AthenaCE organisation (library publisher)
    04  CopyL2C fix, collection question key
    05  CopyC2W fix, workbook columns, source library on collections
    06  section tailoring
    07  category / reference tailoring
    08  library question key
    09  workbook answers (procedure + view)
    10  compliance scores (columns, procedure v1.5, views)
    11  groups, RACI membership, question assignment (procedure v1.6, Groups_Manage, views)
    12  audit switch (Audit/All keyword, AuditEnabled, CodeStore trigger template v1.1, regenerate MasterTriggers)
    13  ISO audit-based default groups, default group per question (procedure v1.7, Groups_Manage v1.1)
    14  user job titles, Users_Manage, Users_View
    15  partner / parent organisations, user roles, Organisations_Manage, Users_Manage v1.1
    16  organisation names up to 80 characters (column, primary key, GETOrganisationID / GETKeywordID)
    17  sign-in: user IDs, password expiry, email 2FA, lock-out, Logins_Manage, Logins_View, Users_Manage v1.2
    18  standard user IDs (GenerateUserID), Users_Manage v1.3, Logins_Manage v1.1
    19  organisation login codes (GenerateOrgCode), Organisations_Manage v1.1, Logins_Manage v1.2
    20  collection titles, workbook exclusions and start dates (procedure v1.8)
    21  excluded questions kept as Not applicable with the reason (procedure v1.9)
    22  Statement of Applicability views (Workbooks_SoA_View, Workbooks_SoA_Summary_View)
    23  inclusion justification on collection questions (Collection_Manage, SoA views updated)
    24  partner access grants (Partner_Access, GetAccessLevel, Partner_Access_Manage), GETOrganisationID accepts login codes
    25  sessions and settings-driven security (Session_*, Security_Permissions, Portal_* views, checks in every procedure)
    26  session purge (Session_Purge, Session_PurgeIfDue, Session_Login v1.1)
    27  task queue (TaskQ, TaskQ_Types, TaskQ_Schedules, TaskQ_Manager; housekeeping moved off sign-in)
    28  evidence (Evidence_Types, Evidence_Requirements, Evidence_Uploads / Findings, Evidence_Submit, AD password-age processor)
    29  organisation directory (Directory_Register, Directory_Resolve) - routes company codes to schemas
    30  choice fields in Keywords (answer sets with scores, RACI, access levels...), Keywords_Manage, procedure v2.0,
        portal views for choices, groups, workbooks, collections and evidence types; CodeStore_Manage denied to the portal
    31  GETKeywordID v1.2 (lookup by organisation ID fixed); schema owned by AppLogin_ACE
    32  passwords hashed in the database (Session_SignIn, Session_SetPassword, Logins_SetPassword); TaskQ_RunAll
    33  library store: publish from a collection, prices, Stripe purchases, charged workbooks, feedback, new-version notices
    34  branding (logo, tagline), view-only persona with show-all, Portal_Header, question views for playbooks / collections
    35  Workbooks_View gives the playbook (standard) name and version
    36  answer types (number with target, document with key questions), risk statements, report views
    37  library playbook: Cyber Essentials Readiness Check (22 questions, every answer type)
    38  ACE.Demo_CopyOrganisation: copy one organisation's demo content into another
    39  organisation hierarchy: tree view, loop guard, Org Admins reach everything below their organisation, roll-up
    02  load ISO 27001 into the Library as -PlaybookVersion (skipped if that version is already loaded)
    90  ACE-DemoClient organisation (ACE only, with -IncludeDemo); its demo content is copied from TF-DemoClient by clients\13
    clients\*.sql  client organisations and their demo data, in name order (with -IncludeClients)

  The password is taken from -Password, then the ACE_SQL_PASSWORD environment variable, otherwise prompted for.
  It is passed to sqlcmd through SQLCMDPASSWORD rather than on the command line.
  Output is written to the console and to logs\rebuild_<schema>_<timestamp>.log.

.EXAMPLE
  .\rebuild.ps1 -IncludeDemo -IncludeClients
.EXAMPLE
  .\rebuild.ps1 -Schema ACE_RVER -PremiumOrgName 'Resolvers Ltd' -PremiumOrgCode ACERVER
.EXAMPLE
  .\rebuild.ps1 -PlaybookVersion 1.1 -Regenerate
#>
param(
  [string]$Server          = 'localhost\SQLEXPRESS',
  [string]$Database        = 'Rtisan_Live',
  [string]$User            = 'AppLogin_ACE',
  [string]$Password        = $env:ACE_SQL_PASSWORD,
  [string]$PasswordPepper  = $env:ACE_PASSWORD_PEPPER,   # script 32: the password secret word (never kept in a script)
  [ValidatePattern('^[A-Za-z][A-Za-z0-9_]{1,30}$')]
  [string]$Schema          = 'ACE',
  [string]$PremiumOrgName,                 # premium only: the client organisation to create in -Schema
  [string]$PremiumOrgCode,                 # premium only: its company code (registered in the ACE directory)
  [string]$PlaybookVersion = '1.0',
  [switch]$Regenerate,                     # rebuild 02 from source\ before running it
  [switch]$IncludeDemo,                    # run 90_ACE_demo_data.sql at the end (ACE only)
  [switch]$IncludeClients,                 # run clients\*.sql (ACE) or clients\<Schema>\*.sql (premium)
  [switch]$SkipLoad                        # don't run 02
)
$ErrorActionPreference = 'Stop'
$here    = $PSScriptRoot
$Premium = $Schema -ne 'ACE'

$steps = @(
  '01_ACE_schema_plain_english_and_workflow_pk.sql',
  '03_ACE_organisations_AthenaCE_ACEDemo.sql',
  '04_ACE_copy_library_to_collection.sql',
  '05_ACE_copy_collection_to_workbook.sql',
  '06_ACE_workbook_section_tailoring.sql',
  '07_ACE_workbook_category_reference_tailoring.sql',
  '08_ACE_library_questions_key.sql',
  '09_ACE_workbook_answers.sql',
  '10_ACE_compliance_score.sql',
  '11_ACE_groups_raci.sql',
  '12_ACE_audit_switch.sql',
  '13_ACE_iso_groups.sql',
  '14_ACE_users.sql',
  '15_ACE_organisations_partners_roles.sql',
  '16_ACE_organisation_name_80.sql',
  '17_ACE_logins_2fa.sql',
  '18_ACE_standard_user_ids.sql',
  '19_ACE_organisation_login_codes.sql',
  '20_ACE_collection_titles_workbook_exclusions.sql',
  '21_ACE_exclusions_as_not_applicable.sql',
  '22_ACE_statement_of_applicability.sql',
  '23_ACE_inclusion_justification.sql',
  '24_ACE_partner_access.sql',
  '25_ACE_sessions_security.sql',
  '26_ACE_session_purge.sql',
  '27_ACE_task_queue.sql',
  '28_ACE_evidence.sql',
  '29_ACE_directory.sql',
  '30_ACE_keyword_choices_portal_views.sql',
  '31_ACE_getkeywordid_fix_schema_owner.sql',
  '32_ACE_passwords_taskq_run_audit.sql',
  '33_ACE_library_store.sql',
  '34_ACE_branding_persona_question_views.sql',
  '35_ACE_workbook_playbook_name.sql',
  '36_ACE_answer_types_reports.sql',
  '37_ACE_load_cyber_essentials_playbook.sql',
  '38_ACE_demo_copy_organisation.sql',
  '39_ACE_organisation_hierarchy.sql',
  '40_ACE_organisation_admin.sql',
  '41_ACE_record_notes.sql',
  '42_ACE_login_code_prefix.sql',
  '43_ACE_organisation_policy_defaults.sql',
  '44_ACE_library_rules_view.sql'
)
$clone = '00_ACE_clone_base.sql'
$load  = '02_ACE_load_ISO27001_2022_library.sql'
$demo  = '90_ACE_demo_data.sql'

foreach ($f in $steps + $load + $demo + $clone) { if (-not (Test-Path (Join-Path $here $f))) { throw "Missing script: $f" } }
if (-not (Get-Command sqlcmd -ErrorAction SilentlyContinue)) { throw 'sqlcmd not found on PATH.' }
if ($Premium -and $IncludeDemo) { Write-Warning '-IncludeDemo applies to ACE only - ignored for a premium schema.'; $IncludeDemo = $false }
if (($PremiumOrgName -or $PremiumOrgCode) -and -not $Premium) { throw '-PremiumOrgName / -PremiumOrgCode need -Schema <premium schema>.' }
if (($PremiumOrgName -and -not $PremiumOrgCode) -or ($PremiumOrgCode -and -not $PremiumOrgName)) { throw 'Give both -PremiumOrgName and -PremiumOrgCode.' }

if (-not $Password) {
  $sec = Read-Host -AsSecureString "Password for $User on $Server"
  $Password = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
}

$logDir = Join-Path $here 'logs'
$schemaDir = Join-Path $logDir $Schema
New-Item -ItemType Directory -Force $logDir | Out-Null
if ($Premium) { New-Item -ItemType Directory -Force $schemaDir | Out-Null }
$log = Join-Path $logDir ("rebuild_{0}_{1:yyyyMMdd_HHmmss}.log" -f $Schema, (Get-Date))

function Log($msg) { $line = "[{0:HH:mm:ss}] {1}" -f (Get-Date), $msg; Write-Host $line; Add-Content -Path $log -Value $line }

# ACE scripts run as written; for a premium schema they are rewritten: ACE.x -> <S>.x and 'ACE' -> '<S>'.
# Session keys written N'ACE.OrgID' (or N''ACE.OrgID'' inside dynamic SQL) are left alone.
function Convert-Text([string]$text) {
  if (-not $Premium) { return $text }
  $text = [regex]::Replace($text, "(?<!N'{1,2})\bACE\.", "$Schema.")
  return [regex]::Replace($text, "'ACE'", "'$Schema'")
}
function Prepare([string]$file) {
  if (-not $Premium) { return (Join-Path $here $file) }
  $out = Join-Path $schemaDir ($file -replace '[\\/]', '_')
  Set-Content -Path $out -Value (Convert-Text (Get-Content (Join-Path $here $file) -Raw -Encoding UTF8)) -Encoding UTF8
  return $out
}

$oldPwd = $env:SQLCMDPASSWORD
$env:SQLCMDPASSWORD = $Password
$base = @('-S', $Server, '-d', $Database, '-U', $User, '-C', '-b', '-W')

function Run-Sql([string]$file, [string[]]$extra = @(), [switch]$AsWritten) {
  Log "RUN  $file"
  $path = if ($AsWritten) { Join-Path $here $file } else { Prepare $file }
  $out = & sqlcmd @base @extra -i $path 2>&1
  $code = $LASTEXITCODE
  $out | ForEach-Object { "      $_" } | Tee-Object -FilePath $log -Append | Write-Host
  if ($code -ne 0) { Log "FAIL $file (exit $code) - stopping."; throw "Rebuild stopped at $file" }
  Log "OK   $file"
}

function Query([string]$sql, [switch]$AsWritten) {
  if (-not $AsWritten) { $sql = Convert-Text $sql }
  $r = & sqlcmd @base -h -1 -Q "SET NOCOUNT ON; $sql" 2>&1
  if ($LASTEXITCODE -ne 0) { throw "Query failed: $r" }
  return ($r | Where-Object { $_ -and $_.Trim() }) -join ''
}

try {
  Log "Rebuild of schema $Schema on $Server / $Database as $User  (playbook version $PlaybookVersion)"
  Log "Log file: $log"

  if ($Premium) {
    $exists = Query "SELECT COUNT(*) FROM sys.schemas WHERE name = '$Schema'" -AsWritten
    if ([int]$exists -eq 0) {
      $can = Query "SELECT HAS_PERMS_BY_NAME(DB_NAME(), 'DATABASE', 'CREATE SCHEMA')" -AsWritten
      if ([int]$can -ne 1) { throw "$User cannot create schemas. An administrator must run admin\grant_create_schema.sql once on this server." }
      Log "RUN  create schema $Schema (owner $User)"
      Query "EXEC ('CREATE SCHEMA [$Schema] AUTHORIZATION [$User]'); SELECT 1" -AsWritten | Out-Null
      Log "OK   schema $Schema created"
    }
    Run-Sql $clone @('-v', "Schema=$Schema", 'SourceSchema=ACE') -AsWritten
  }

  foreach ($f in $steps) {
    if ($f -like '32_*') { Run-Sql $f @('-v', "PasswordPepper=$(if ($PasswordPepper) { $PasswordPepper } else { '-' })") }
    else { Run-Sql $f }
  }

  if ($Regenerate) {
    Log 'RUN  source\gen_load_sql.ps1'
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'source\gen_load_sql.ps1') | ForEach-Object { Log "      $_" }
    if ($LASTEXITCODE -ne 0) { throw 'Generator failed' }
  }

  if ($SkipLoad) { Log "SKIP $load (-SkipLoad)" }
  else {
    $v = $PlaybookVersion.Replace("'", "''")
    $exists = Query ("SELECT COUNT(*) FROM ACE.Playbooks_Library WHERE OrganisationsID = ACE.GETOrganisationID('GETID','/AthenaCE') " +
                     "AND pbName = 'ISO/IEC 27001:2022 Information Security' AND pbVersion = '$v'")
    if ([int]$exists -gt 0) { Log "SKIP $load (version $PlaybookVersion already in the library)" }
    else { Run-Sql $load @('-v', "pbVersion=$PlaybookVersion") }
  }

  if ($PremiumOrgName) {
    $n = $PremiumOrgName.Replace("'", "''"); $c = $PremiumOrgCode.ToUpper().Replace("'", "''")
    Log "RUN  premium organisation '$PremiumOrgName' ($c) in $Schema"
    $owner = Query ("SELECT ISNULL((SELECT TOP 1 CONCAT(oName, ' (', oSchemaName, ')') FROM ACE.Organisations WHERE oLoginCode = '$c' AND oName <> '$n'), '')") -AsWritten
    if ($owner) { throw "Company code $c is already used by $owner." }
    $r = Query ("IF NOT EXISTS (SELECT 1 FROM ACE.Organisations WHERE oName = '$n') BEGIN " +
                "DECLARE @o TABLE (c1 nvarchar(max),c2 nvarchar(max),c3 nvarchar(max),c4 nvarchar(max),c5 nvarchar(max),c6 nvarchar(max),c7 nvarchar(max),c8 nvarchar(max),c9 nvarchar(max),c10 nvarchar(max),c11 nvarchar(max),c12 nvarchar(max),c13 nvarchar(max),c14 nvarchar(max),c15 nvarchar(max),c16 nvarchar(max),c17 nvarchar(max)); " +
                "INSERT @o EXEC ACE.Organisations_Manage 'ADD', @inName = '$n', @inType = 'Customer', @inCode = '$c', @inBy = 'Setup'; END; " +
                "SELECT CONCAT(oName, ' ', oLoginCode, ' ', oSchemaName) FROM ACE.Organisations WHERE oName = '$n'")
    Log "      $r"
    $r = Query ("DECLARE @d TABLE (a varchar(80), b varchar(20), c sysname); INSERT @d EXEC ACE.Directory_Register '$n', '$c', '$Schema', 'Setup'; " +
                "SELECT CONCAT('Directory: ', a, ' -> ', c, ' (', b, ')') FROM @d") -AsWritten
    Log "      $r"
    Log "OK   premium organisation"
  }

  if ($IncludeDemo) { Run-Sql $demo @('-v', "pbVersion=$PlaybookVersion") }

  # playbook engine v2 (shared with CFGC: sql\shared), then, for ACE with its demo data, the v2 library and demo
  # (46: from the version 1 library and workbooks just loaded) and the switch-over (47: version 1 data cleared)
  Log "RUN  shared playbook engine (sql\shared\install-shared.ps1 -Schema $Schema)"
  & (Join-Path $here 'shared\install-shared.ps1') -Schema $Schema -Server $Server -Database $Database
  if ($Schema -eq 'ACE' -and $IncludeDemo) {
    Run-Sql '46_ACE_engine_v2_seed.sql'
    Run-Sql '47_ACE_engine_v2_switchover.sql'
  }

  if ($IncludeClients) {
    $cdir = if ($Premium) { Join-Path (Join-Path $here 'clients') $Schema } else { Join-Path $here 'clients' }
    if (Test-Path $cdir) {
      foreach ($cf in Get-ChildItem $cdir -Filter '*.sql' -File | Sort-Object Name) {
        Run-Sql ($cf.FullName.Substring($here.Length + 1)) @('-v', "pbVersion=$PlaybookVersion")
      }
    } else { Log "SKIP clients (no folder $cdir)" }
  }

  $summary = Query ("SELECT CONCAT('Schema ${Schema}: organisations ', (SELECT COUNT(*) FROM ACE.Organisations), ', library playbooks ', (SELECT COUNT(*) FROM ACE.Playbooks WHERE KindID = ACE.KW('PlaybookKind', 'Library')), " +
                    "', collections ', (SELECT COUNT(*) FROM ACE.Playbooks WHERE KindID = ACE.KW('PlaybookKind', 'Collection')), ', workbooks ', (SELECT COUNT(*) FROM ACE.Workbooks WHERE PlaybooksID IS NOT NULL), ', groups ', (SELECT COUNT(*) FROM ACE.Groups), " +
                    "', users ', (SELECT COUNT(*) FROM ACE.Users), ', logins ', (SELECT COUNT(*) FROM ACE.Logins), ', partner grants ', (SELECT COUNT(*) FROM ACE.Partner_Access WHERE paRevokedDate IS NULL), " +
                    "', queued tasks ', (SELECT COUNT(*) FROM ACE.TaskQ WHERE tqStatus = 'Queued'), ', evidence uploads ', (SELECT COUNT(*) FROM ACE.Evidence_Uploads), " +
                    "', MasterTriggers ', (SELECT COUNT(*) FROM sys.triggers WHERE OBJECT_SCHEMA_NAME(parent_id) = 'ACE' AND name LIKE '%[_]MasterTrigger'), " +
                    "', guarded procedures ', (SELECT COUNT(*) FROM sys.sql_modules WHERE OBJECT_SCHEMA_NAME(object_id) = 'ACE' AND definition LIKE '%---- security check (ACE.Security_Permissions%'), " +
                    "', playbook engine ', CASE WHEN OBJECT_ID('ACE.Playbook_Manage') IS NOT NULL THEN 'v2' ELSE '?' END)")
  Log "DONE $summary"
}
finally {
  $env:SQLCMDPASSWORD = $oldPwd
}



