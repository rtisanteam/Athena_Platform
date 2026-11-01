# Builds ..\02_ACE_load_ISO27001_2022_library.sql from the two pipe-delimited source files in this folder.
# See README.md for the file formats.
param(
  [string]$DataFile  = (Join-Path $PSScriptRoot 'iso27001_data.txt'),
  [string]$PlainFile = (Join-Path $PSScriptRoot 'iso27001_plain.txt'),
  [string]$OutFile   = (Join-Path (Split-Path $PSScriptRoot -Parent) '02_ACE_load_ISO27001_2022_library.sql')
)
$ErrorActionPreference = 'Stop'
function Q($s) { if ($null -eq $s) { 'NULL' } else { "'" + ($s -replace "'", "''") + "'" } }

$sectionNames = @{
  '4'='4 Context of the organization'; '5'='5 Leadership'; '6'='6 Planning'; '7'='7 Support'
  '8'='8 Operation'; '9'='9 Performance evaluation'; '10'='10 Improvement'
  'A.5'='A.5 Organizational controls'; 'A.6'='A.6 People controls'
  'A.7'='A.7 Physical controls'; 'A.8'='A.8 Technological controls'
}
$categoryNames = @{ 'A.5'='Organizational'; 'A.6'='People'; 'A.7'='Physical'; 'A.8'='Technological' }
# Default group (department) for each Responsible role - how an ISO 27001 audit hands out questions.
# Group names must match the /System DefaultGroup keywords (script 13).
$roleGroup = @{
  'Top Management' = 'Executive';   'CISO' = 'Security';            'ISMS Manager' = 'Security'
  'Security Ops Lead' = 'Security Operations';  'IT Manager' = 'IT'; 'Dev Lead' = 'Development'
  'HR Manager' = 'HR';              'Facilities Manager' = 'Facilities'; 'Legal / DPO' = 'Legal & Privacy'
  'Procurement Lead' = 'Procurement'; 'BC Manager' = 'Operations';  'PMO Lead' = 'Operations'
  'Internal Auditor' = 'Internal Audit'
}
$allStaff = @('A.5.1','A.5.10','A.7.7')

$plain = @{}
foreach ($l in Get-Content $PlainFile -Encoding UTF8) { if ($l.Trim()) { $k,$v = $l.Split('|',2); $plain[$k] = $v } }

$values = @(); $order = 0; $seen = @{}
foreach ($line in Get-Content $DataFile -Encoding UTF8) {
  if (-not $line.Trim()) { continue }
  $num, $title, $resp, $q, $d = $line.Split('|')
  if (-not $plain.ContainsKey($num)) { throw "No plain-English text for $num" }
  $order += 10; $seen[$num] = 1
  if ($num.StartsWith('A.')) {
    $key = ($num.Split('.')[0..1]) -join '.'; $cat = $categoryNames[$key]; $set = 'Implementation'
    $acc = if ($resp -eq 'Top Management') { 'Top Management' } else { 'CISO' }
  } else { $key = $num.Split('.')[0]; $cat = 'ISMS Requirement'; $set = 'Conformity'; $acc = 'Top Management' }
  $comm = if ($resp -eq 'ISMS Manager') { 'CISO' } else { 'ISMS Manager' }
  if (-not $roleGroup.ContainsKey($resp)) { throw "No default group for Responsible role '$resp' on $num - add it to $roleGroup" }
  $grp  = $roleGroup[$resp]
  $inf  = if ($key -eq 'A.6' -or $allStaff -contains $num) { 'All Staff' } else { 'Top Management' }
  foreach ($chk in @(@($num,10),@($sectionNames[$key],60),@($title,60),@($q,400),@($d,400),@($plain[$num],600),@($resp,20))) {
    if ($chk[0].Length -gt $chk[1]) { throw "Too long for $num : '$($chk[0])' ($($chk[0].Length) > $($chk[1]))" }
  }
  $values += "    ($order, $(Q $num), $(Q $sectionNames[$key]), $(Q $title), $(Q $q), $(Q $d), $(Q $plain[$num]), $(Q $cat), $(Q $set), $(Q $resp), $(Q $acc), $(Q $comm), $(Q $inf), $(Q $grp))"
}
foreach ($k in $plain.Keys) { if (-not $seen.ContainsKey($k)) { throw "Plain text for unknown item $k" } }

$desc = 'Assessment playbook for ISO/IEC 27001:2022, incorporating Amendment 1:2024 (climate action changes). Covers the ISMS requirements in clauses 4 to 10 and the 93 Annex A reference controls across four themes: Organizational (37), People (8), Physical (14) and Technological (34). Each item has an auditor question, evidence guidance and a plain-English version for businesses without auditors. Control titles reference the standard; question wording is Rtisan''s. Assessors should hold a licensed copy of ISO/IEC 27001:2022.'

$sql = @"
/*  AthenaCE - load ISO/IEC 27001:2022 into the Playbook Library (owner /AthenaCE - create it first with 03_ACE_organisations_AthenaCE_ACEDemo.sql)
    Generated $(Get-Date -Format 'yyyy-MM-dd HH:mm'). Requires scripts 01 and 03-30 (30 adds the ResponseSet_ keywords and pbqrKeywordsID).
    Creates: 1 Playbooks_Library row, $($values.Count) questions, plus responses, categories and RACI workflows per question.
    All *ID keys are set by the MasterTriggers. Runs in one transaction; stops if the playbook already exists.

    The playbook version is a sqlcmd variable and must be supplied:
        sqlcmd -S localhost\SQLEXPRESS -d Rtisan_Live -U AppLogin_ACE -P ... -C -v pbVersion=1.1 -i 02_ACE_load_ISO27001_2022_library.sql
    In SSMS / Azure Data Studio switch on SQLCMD mode and add this line at the top first:
        :setvar pbVersion 1.1
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @pbVersionIn varchar(100)  = '`$(pbVersion)';
IF LEFT(@pbVersionIn, 2) = CHAR(36) + '(' BEGIN RAISERROR('pbVersion was not supplied - run with sqlcmd -v pbVersion=<version> (or :setvar pbVersion in SQLCMD mode).', 16, 1); RETURN; END
IF LTRIM(RTRIM(@pbVersionIn)) = '' OR LEN(@pbVersionIn) > 10 BEGIN RAISERROR('pbVersion "%s" must be 1 to 10 characters.', 16, 1, @pbVersionIn); RETURN; END

DECLARE @pbName      varchar(60)   = 'ISO/IEC 27001:2022 Information Security',
        @pbVersion   varchar(10)   = LTRIM(RTRIM(@pbVersionIn)),
        @pbDesc      varchar(4000) = $(Q $desc),
        @OrgID       varchar(20)   = ACE.GETOrganisationID('GETID', '/AthenaCE'),
        @ActiveID    varchar(20)   = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @LibID       varchar(20),
        @Now         datetime      = GETDATE(),
        @By          varchar(20)   = 'System';

IF @OrgID IS NULL OR @ActiveID IS NULL BEGIN RAISERROR('Could not resolve /AthenaCE organisation or RecordState/Active keyword.', 16, 1); RETURN; END
IF EXISTS (SELECT 1 FROM ACE.Playbooks_Library WHERE OrganisationsID = @OrgID AND pbName = @pbName AND pbVersion = @pbVersion)
BEGIN RAISERROR('Playbook %s v%s already exists in the library - nothing loaded.', 16, 1, @pbName, @pbVersion); RETURN; END

DECLARE @Q TABLE (
    QOrder int, QNumber varchar(10), Section varchar(60), SubSection varchar(60),
    Question varchar(400), Descr varchar(400), Plain varchar(600), Category varchar(4000),
    ResponseSet varchar(20), R varchar(20), A varchar(400), C varchar(20), I varchar(20), GroupName varchar(60));

INSERT INTO @Q VALUES
$($values -join ",`r`n");

-- answer sets come from the Keywords choice lists (ResponseSet_<name>), so text, order, score and the
-- "comment or evidence required" flag are maintained in one place (ACE.Keywords_Manage 'SETCHOICE')
DECLARE @R TABLE (ResponseSet varchar(20), pbqrOrder int, pbqrResponse varchar(400), pbqrIsRequired varchar(20), pbqrScore decimal(5,2), KeywordsID nvarchar(20));
INSERT INTO @R
SELECT  REPLACE(k.kCategoryName, 'ResponseSet_', ''), k.kOrder, k.kName,
        CASE WHEN k.kRequiresDetail = 1 THEN 'Yes' ELSE 'No' END, k.kSelectedValue, k.KeywordsID
FROM    ACE.Keywords k
WHERE   k.OrganisationsID = ACE.GETOrganisationID('GETID', '/System') AND k.kCategoryName LIKE 'ResponseSet[_]%';

DECLARE @MissingSets varchar(400) = (SELECT STRING_AGG(s.ResponseSet, ', ') FROM (SELECT DISTINCT ResponseSet FROM @Q) s
                                     WHERE NOT EXISTS (SELECT 1 FROM @R r WHERE r.ResponseSet = s.ResponseSet));
IF @MissingSets IS NOT NULL BEGIN RAISERROR('No ResponseSet_ keywords for: %s - nothing loaded.', 16, 1, @MissingSets); RETURN; END
BEGIN TRAN;

INSERT INTO ACE.Playbooks_Library (StatusID, OrganisationsID, pbName, pbVersion, pbDescription, Created, CreatedBy)
VALUES (@ActiveID, @OrgID, @pbName, @pbVersion, @pbDesc, @Now, @By);

SELECT @LibID = Playbooks_LibraryID FROM ACE.Playbooks_Library
WHERE  OrganisationsID = @OrgID AND pbName = @pbName AND pbVersion = @pbVersion;

INSERT INTO ACE.PlayBooks_Library_Questions
       (StatusID, Playbooks_LibraryID, pbqSection, pbqSubSection, pbqQOrder, pbqQNumber,
        pbqQuestion, pbqQuestionDescription, pbqQuestionPlain, pbqGroupName, Created, CreatedBy)
SELECT  @ActiveID, @LibID, Section, SubSection, QOrder, QNumber, Question, Descr, Plain, GroupName, @Now, @By
FROM    @Q ORDER BY QOrder;

-- map each staged row to the question ID the trigger generated
DECLARE @Map TABLE (QNumber varchar(10), QuestionID varchar(20));
INSERT INTO @Map
SELECT pbqQNumber, PlayBooks_Library_QuestionsID FROM ACE.PlayBooks_Library_Questions WHERE Playbooks_LibraryID = @LibID;

INSERT INTO ACE.PlayBooks_Library_Questions_Responses
       (StatusID, PlayBooks_Library_QuestionsID, pbqrOrder, pbqrResponse, pbqrIsRequired, pbqrScore, pbqrKeywordsID, Created, CreatedBy)
SELECT  @ActiveID, m.QuestionID, r.pbqrOrder, r.pbqrResponse, r.pbqrIsRequired, r.pbqrScore, r.KeywordsID, @Now, @By
FROM    @Q q JOIN @Map m ON m.QNumber = q.QNumber JOIN @R r ON r.ResponseSet = q.ResponseSet
ORDER BY q.QOrder, r.pbqrOrder;

INSERT INTO ACE.PlayBooks_Library_Questions_Categories
       (StatusID, OrganisationsID, PlayBooks_Library_QuestionsID, pbqcCategoryName, Created, CreatedBy)
SELECT  @ActiveID, @OrgID, m.QuestionID, q.Category, @Now, @By
FROM    @Q q JOIN @Map m ON m.QNumber = q.QNumber ORDER BY q.QOrder;

INSERT INTO ACE.PlayBooks_Library_Questions_Workflows
       (StatusID, OrganisationsID, PlayBooks_Library_QuestionsID, pbqwResponsible, pbqwAccountable,
        pbqwCommunicated, pbqwInformed, Created, CreatedBy)
SELECT  @ActiveID, @OrgID, m.QuestionID, q.R, q.A, q.C, q.I, @Now, @By
FROM    @Q q JOIN @Map m ON m.QNumber = q.QNumber ORDER BY q.QOrder;

IF (SELECT COUNT(*) FROM @Map) <> (SELECT COUNT(*) FROM @Q)
BEGIN ROLLBACK; RAISERROR('Question count mismatch - rolled back.', 16, 1); RETURN; END

COMMIT;

EXEC ACE.Playbooks_Library_Catalog_Manage 'REFRESH';

SELECT  LibraryID = @LibID,
        Questions  = (SELECT COUNT(*) FROM ACE.PlayBooks_Library_Questions WHERE Playbooks_LibraryID = @LibID),
        Responses  = (SELECT COUNT(*) FROM ACE.PlayBooks_Library_Questions_Responses  x JOIN @Map m ON m.QuestionID = x.PlayBooks_Library_QuestionsID),
        Categories = (SELECT COUNT(*) FROM ACE.PlayBooks_Library_Questions_Categories x JOIN @Map m ON m.QuestionID = x.PlayBooks_Library_QuestionsID),
        Workflows  = (SELECT COUNT(*) FROM ACE.PlayBooks_Library_Questions_Workflows  x JOIN @Map m ON m.QuestionID = x.PlayBooks_Library_QuestionsID);
"@
Set-Content -Path $OutFile -Value $sql -Encoding UTF8
Write-Host "Wrote $OutFile with $($values.Count) questions"





