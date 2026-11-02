/*  38_ACE_demo_copy_organisation.sql  (release 6.11.2.001)

    ACE.Demo_CopyOrganisation @inFrom, @inTo - copies one organisation's demo content into another, e.g. the
    TF-DemoClient demo into ACE-DemoClient:
      1. people (active users), with the same names, job titles and roles; email addresses move to the target's
         .example domain (tony.org-admin@tf-democlient.example -> tony.org-admin@ace-democlient.example);
         a login is created (invited, standard user ID) for everyone who has one in the source
      2. their group roles (RACI)
      3. collections (same library playbook and title), with inclusion justifications
      4. workbooks, with the same name, dates, filters, exclusions and reason
      5. answers (choice, number and document answers, comments, who answered and when)
      6. evidence uploads and their findings
    Anything the target already has is left alone, so it is safe to run again. Portal: Portal Admins only.
        EXEC ACE.Demo_CopyOrganisation 'TFDE', 'ACED';
*/
SET NOCOUNT ON;
GO

CREATE OR ALTER PROCEDURE ACE.Demo_CopyOrganisation (
        @inFrom     varchar(81),            -- company code, OrganisationsID or /Name
        @inTo       varchar(81),
        @inBy       varchar(60) = 'Demo'
)
as
--[Purpose : copy an organisation's demo content (people, groups, collections, workbooks, answers, evidence)
--[ChangeLog
--[1.0              02/11/26    Rab / Claude    Initial release
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check('Demo_CopyOrganisation', 'COPY', ACE.Session_OrgOf('Org', @inTo), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'ACE.UserID') as varchar(60)), @inBy)

set nocount on
set xact_abort on
declare @From nvarchar(20) = ACE.GETOrganisationID('GETID', @inFrom),
        @To   nvarchar(20) = ACE.GETOrganisationID('GETID', @inTo),
        @Domain varchar(60), @n int,
        @UsersAdded int = 0, @LoginsAdded int = 0, @RolesAdded int = 0, @CollectionsAdded int = 0, @WorkbooksAdded int = 0,
        @AnswersCopied int = 0, @EvidenceCopied int = 0
if @From is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inFrom); return 1; END
if @To   is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inTo); return 1; END
if @From = @To  BEGIN raiserror('Copy to a different organisation.', 16, 1); return 1; END
select @Domain = lower(replace(oName, ' ', '')) + '.example' from ACE.Organisations where OrganisationsID = @To

-- procedure results are captured so the caller only sees the summary
declare @U  table (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max),
                   c8 nvarchar(max), c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max));   -- Users_View
declare @L  table (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max),
                   c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max), c13 nvarchar(max), c14 nvarchar(max), c15 nvarchar(max), c16 nvarchar(max),
                   c17 nvarchar(max), c18 nvarchar(max), c19 nvarchar(max), c20 nvarchar(max), c21 nvarchar(max), c22 nvarchar(max), c23 nvarchar(max), c24 nvarchar(max),
                   c25 nvarchar(max));                                                                                                                     -- Logins_View
declare @G  table (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max),
                   c7 nvarchar(max), c8 nvarchar(max), c9 nvarchar(max), c10 nvarchar(max), c11 nvarchar(max), c12 nvarchar(max));                         -- Groups_Members_View
declare @C8 table (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max));
declare @T  table (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max));

---------------------------------------------------------------------------------------------- 1. people and logins
declare @Users table (SourceUsersID nvarchar(20), SourceEmail varchar(60), SourceLogin nvarchar(60),
                      First varchar(30), Last varchar(30), Middle varchar(30), JobTitle varchar(100), Role varchar(50),
                      TargetEmail varchar(60), TargetUsersID nvarchar(20), TargetLogin nvarchar(60), HasLogin bit)
insert into @Users (SourceUsersID, SourceEmail, SourceLogin, First, Last, Middle, JobTitle, Role, TargetEmail, HasLogin)
select  u.UsersID, u.uEmailAddress, u.uLoginAccount, u.uFirstName, u.uLastName, u.uMiddleName, u.uJobTitle, isnull(r.kName, 'User'),
        left(left(u.uEmailAddress, charindex('@', u.uEmailAddress)) + @Domain, 60),
        cast(case when exists (select 1 from ACE.Logins l where l.UsersID = u.UsersID) then 1 else 0 end as bit)
from    ACE.Users u
join    ACE.Keywords st on st.KeywordsID = u.StatusID and st.kName = 'Active'
left join ACE.Keywords r on r.KeywordsID = u.uRoleID
where   u.OrganisationsID = @From

declare @Src nvarchar(20), @First varchar(30), @Last varchar(30), @Middle varchar(30), @Title varchar(100), @Role varchar(50), @Email varchar(60), @Has bit
declare uc cursor local fast_forward for select SourceUsersID, First, Last, Middle, JobTitle, Role, TargetEmail, HasLogin from @Users
open uc; fetch next from uc into @Src, @First, @Last, @Middle, @Title, @Role, @Email, @Has
while @@fetch_status = 0 BEGIN
    if not exists (select 1 from ACE.Users where OrganisationsID = @To and uEmailAddress = @Email) BEGIN
        delete @U
        insert @U exec ACE.Users_Manage 'ADD', @To, @inFirstName = @First, @inMiddleName = @Middle, @inLastName = @Last,
                       @inEmail = @Email, @inJobTitle = @Title, @inRole = @Role, @inBy = @inBy
        set @UsersAdded += 1
    END
    if @Has = 1 and not exists (select 1 from ACE.Logins l join ACE.Users u on u.UsersID = l.UsersID
                                where u.OrganisationsID = @To and u.uEmailAddress = @Email) BEGIN
        delete @L
        insert @L exec ACE.Logins_Manage 'CREATE', @inOrg = @To, @inUser = @Email, @inBy = @inBy
        set @LoginsAdded += 1
    END
    fetch next from uc into @Src, @First, @Last, @Middle, @Title, @Role, @Email, @Has
END
close uc; deallocate uc

update  m set TargetUsersID = u.UsersID, TargetLogin = u.uLoginAccount
from    @Users m join ACE.Users u on u.OrganisationsID = @To and u.uEmailAddress = m.TargetEmail

---------------------------------------------------------------------------------------------- 2. group roles
declare @Group varchar(60), @RACI char(1)
declare gc cursor local fast_forward for
    select g.gName, m.gmRACI, x.TargetEmail
    from   ACE.Groups_Members m
    join   ACE.Groups g on g.GroupsID = m.GroupsID
    join   @Users x on x.SourceUsersID = m.UsersID
    where  g.OrganisationsID = @From
open gc; fetch next from gc into @Group, @RACI, @Email
while @@fetch_status = 0 BEGIN
    if not exists (select 1 from ACE.Groups_Members_View where OrganisationsID = @To and GroupName = @Group and uEmailAddress = @Email) BEGIN
        delete @G
        insert @G exec ACE.Groups_Manage 'ADDMEMBER', @inOrg = @To, @inGroup = @Group, @inUser = @Email, @inRACI = @RACI, @inBy = @inBy
        set @RolesAdded += 1
    END
    fetch next from gc into @Group, @RACI, @Email
END
close gc; deallocate gc

---------------------------------------------------------------------------------------------- 3. collections
declare @Cols table (SourceCol nvarchar(20), TargetCol nvarchar(20))
declare @SrcCol nvarchar(20), @Lib nvarchar(20), @ColTitle varchar(100), @TgtCol nvarchar(20)
declare cc cursor local fast_forward for
    select Playbooks_CollectionID, Playbooks_LibraryID, pbTitle from ACE.Playbooks_Collection
    where  OrganisationsID = @From and pbRetired is null and Playbooks_LibraryID is not null
open cc; fetch next from cc into @SrcCol, @Lib, @ColTitle
while @@fetch_status = 0 BEGIN
    set @TgtCol = (select top 1 Playbooks_CollectionID from ACE.Playbooks_Collection
                   where OrganisationsID = @To and Playbooks_LibraryID = @Lib and pbRetired is null order by ID)
    if @TgtCol is null BEGIN
        delete @C8
        insert @C8 exec ACE.Playbooks_Library_Catalog_Manage 'CopyL2C', @Lib, @To, @inTitle = @ColTitle
        set @TgtCol = (select top 1 Playbooks_CollectionID from ACE.Playbooks_Collection
                       where OrganisationsID = @To and Playbooks_LibraryID = @Lib and pbRetired is null order by ID)
        set @CollectionsAdded += 1
    END
    else if isnull((select pbTitle from ACE.Playbooks_Collection where Playbooks_CollectionID = @TgtCol), '') <> isnull(@ColTitle, '') BEGIN
        delete @T
        insert @T exec ACE.Playbooks_Library_Catalog_Manage 'SETTITLE', @TgtCol, @inTitle = @ColTitle
    END
    insert @Cols values (@SrcCol, @TgtCol)

    -- why each control is included (only where the target has nothing recorded)
    update  t set pbqInclusionBasis = s.pbqInclusionBasis, pbqInclusionJustification = s.pbqInclusionJustification,
                  Modified = getdate(), ModifiedBy = left(@inBy, 20)
    from    ACE.PlayBooks_Collection_Questions t
    join    ACE.PlayBooks_Collection_Questions s on s.Playbooks_CollectionID = @SrcCol and s.pbqQNumber = t.pbqQNumber
    where   t.Playbooks_CollectionID = @TgtCol and t.pbqInclusionBasis is null and t.pbqInclusionJustification is null
    and     (s.pbqInclusionBasis is not null or s.pbqInclusionJustification is not null)

    fetch next from cc into @SrcCol, @Lib, @ColTitle
END
close cc; deallocate cc

---------------------------------------------------------------------------------------------- 4. workbooks
declare @Wbs table (SourceWB nvarchar(20), TargetWB nvarchar(20))
declare @SrcWB nvarchar(20), @WBName varchar(60), @Start datetime, @Due datetime, @Sec varchar(1000), @Cat varchar(1000),
        @Refs varchar(4000), @Excl varchar(4000), @Reason varchar(4000), @TgtWB nvarchar(20)
declare wc cursor local fast_forward for
    select w.WorkbooksID, c.TargetCol, w.WorkBookName, w.AssignedDate, w.DueDate, w.SectionFilter, w.CategoryFilter,
           w.ReferenceFilter, w.ExcludeFilter, w.ExclusionReason
    from   ACE.Workbooks w join @Cols c on c.SourceCol = w.PlayBooks_CollectionID
    order  by w.ID
open wc; fetch next from wc into @SrcWB, @TgtCol, @WBName, @Start, @Due, @Sec, @Cat, @Refs, @Excl, @Reason
while @@fetch_status = 0 BEGIN
    set @TgtWB = (select top 1 WorkbooksID from ACE.Workbooks where PlayBooks_CollectionID = @TgtCol and WorkBookName = @WBName)
    if @TgtWB is null BEGIN
        delete @C8
        insert @C8 exec ACE.Playbooks_Library_Catalog_Manage 'CopyC2W', @TgtCol, @WBName,
                        @inDueDate = @Due, @inSections = @Sec, @inCategories = @Cat, @inReferences = @Refs,
                        @inExcludeReferences = @Excl, @inExclusionReason = @Reason, @inStartDate = @Start
        set @TgtWB = (select top 1 WorkbooksID from ACE.Workbooks where PlayBooks_CollectionID = @TgtCol and WorkBookName = @WBName)
        set @WorkbooksAdded += 1
    END
    insert @Wbs values (@SrcWB, @TgtWB)
    fetch next from wc into @SrcWB, @TgtCol, @WBName, @Start, @Due, @Sec, @Cat, @Refs, @Excl, @Reason
END
close wc; deallocate wc

---------------------------------------------------------------------------------------------- 5. answers (only questions the target has not answered)
BEGIN TRAN
    update  ta
    set     PlayBooks_Collection_Questions_ResponsesID = tr.PlayBooks_Collection_Questions_ResponsesID,
            ChoiceAnswer    = sa.ChoiceAnswer,
            MultiAnswer     = sa.MultiAnswer,
            AnswerComment   = sa.AnswerComment,
            Fileupload      = sa.Fileupload,
            AnsweredBy      = coalesce((select top 1 TargetEmail from @Users where SourceEmail = sa.AnsweredBy),
                                       (select top 1 TargetLogin from @Users where SourceLogin = sa.AnsweredBy), sa.AnsweredBy),
            AnsweredDate    = sa.AnsweredDate,
            AnswerNumber    = sa.AnswerNumber,
            AnswerResult    = sa.AnswerResult,
            AnswerFileName  = sa.AnswerFileName,
            AnswerFilePath  = sa.AnswerFilePath,
            Modified        = getdate(),
            ModifiedBy      = left(@inBy, 20)
    from    ACE.Workbooks_Assignments ta
    join    @Wbs m on m.TargetWB = ta.WorkbooksID
    join    ACE.Workbooks_Assignments sa on sa.WorkbooksID = m.SourceWB and sa.pbqQReference = ta.pbqQReference
    join    ACE.PlayBooks_Collection_Questions_Responses sr on sr.PlayBooks_Collection_Questions_ResponsesID = sa.PlayBooks_Collection_Questions_ResponsesID
    join    ACE.PlayBooks_Collection_Questions_Responses tr on tr.PlayBooks_Collection_QuestionsID = ta.PlayBooks_Collection_QuestionsID
                                                           and tr.pbqrResponse = sr.pbqrResponse
    where   ta.PlayBooks_Collection_Questions_ResponsesID is null
    set @AnswersCopied = @@rowcount

    update  w
    set     CompletedQuestions = (select count(*) from ACE.Workbooks_Assignments a
                                  where a.WorkbooksID = w.WorkbooksID and a.PlayBooks_Collection_Questions_ResponsesID is not null)
    from    ACE.Workbooks w join @Wbs m on m.TargetWB = w.WorkbooksID
COMMIT

---------------------------------------------------------------------------------------------- 6. evidence and findings
declare @Ev table (SourceID bigint, TargetID bigint)
declare @SrcEv bigint, @NewEv bigint
declare ec cursor local fast_forward for
    select e.ID from ACE.Evidence_Uploads e join @Wbs m on m.SourceWB = e.WorkbooksID
    where  not exists (select 1 from ACE.Evidence_Uploads t
                       where t.WorkbooksID = m.TargetWB and t.EvidenceType = e.EvidenceType
                       and isnull(t.QuestionRef, '') = isnull(e.QuestionRef, '') and isnull(t.FileName, '') = isnull(e.FileName, ''))
    order  by e.ID
open ec; fetch next from ec into @SrcEv
while @@fetch_status = 0 BEGIN
    insert into ACE.Evidence_Uploads (OrganisationsID, WorkbooksID, Workbooks_AssignmentsID, QuestionRef, EvidenceType, FileName, StoragePath,
                                      Content, Parameters, euStatus, Summary, OverallRisk, RowsProcessed, TaskQID, SubmittedBy, Submitted, Processed)
    select  @To, m.TargetWB,
            (select top 1 a.Workbooks_AssignmentsID from ACE.Workbooks_Assignments a where a.WorkbooksID = m.TargetWB and a.pbqQReference = e.QuestionRef),
            e.QuestionRef, e.EvidenceType, e.FileName, e.StoragePath, e.Content, e.Parameters, e.euStatus, e.Summary, e.OverallRisk,
            e.RowsProcessed, null,
            coalesce((select top 1 TargetLogin from @Users where SourceLogin = e.SubmittedBy),
                     (select top 1 TargetEmail from @Users where SourceEmail = e.SubmittedBy), e.SubmittedBy),
            e.Submitted, e.Processed
    from    ACE.Evidence_Uploads e join @Wbs m on m.SourceWB = e.WorkbooksID
    where   e.ID = @SrcEv
    set @NewEv = scope_identity()
    update ACE.Evidence_Uploads set Evidence_UploadsID = concat('EV', @NewEv) where ID = @NewEv
    insert into ACE.Evidence_Findings (EvidenceUploadID, OrganisationsID, SortOrder, Category, ItemCount, RiskScore, Detail)
    select @NewEv, @To, SortOrder, Category, ItemCount, RiskScore, Detail from ACE.Evidence_Findings where EvidenceUploadID = @SrcEv
    set @EvidenceCopied += 1
    fetch next from ec into @SrcEv
END
close ec; deallocate ec

select  CopiedFrom = (select oName from ACE.Organisations where OrganisationsID = @From),
        CopiedTo   = (select oName from ACE.Organisations where OrganisationsID = @To),
        UsersAdded = @UsersAdded, LoginsAdded = @LoginsAdded, GroupRolesAdded = @RolesAdded,
        CollectionsAdded = @CollectionsAdded, WorkbooksAdded = @WorkbooksAdded, AnswersCopied = @AnswersCopied, EvidenceCopied = @EvidenceCopied
return 0
GO

MERGE ACE.Security_Permissions AS t
USING (VALUES ('Demo_CopyOrganisation', '*', 'PortalAdmin', 'copy one organisation''s demo content into another')) AS s (ProcName, Command, Requirement, Notes)
ON    t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'Setup');
GO
