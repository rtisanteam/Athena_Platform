/*  21_CFG_playbooks_modules.sql  (CFGC 6.11.11.003 - the playbook engine: procedures, views, answer sets)

    Athena-CE's playbook modules as at release 6.11.9.003, rewritten to the CFG schema, in dependency order:
        Playbooks_Library_Catalog_Manage (CopyL2C: library -> collection; CopyC2W: collection -> workbook), Collection_Manage,
        Workbooks_Answer_Manage, Workbooks_Answer_Value, the library / collection / workbook views and their Portal_ views.
    CFGC differences from Athena-CE:
      - no library store: no purchase check when copying, no prices or new-version notices on collections
      - no evidence analysis: a Document answer keeps the uploaded file with the answer
      - Workbooks_Answer_Value also answers TEXT and DATE questions (recorded as "Answered", the text or date in the comment)
      - answer sets for CFGC's own question kinds: Answered (text, date), Action (a step the system runs), Review (a result
        someone checks), Mapped (which column of the client's file holds a field), Approval (sign-off)
    Also brings back, now that the playbook tables exist: Session_OrgOf (Collection, Workbook, Assignment, Library),
    Notes_Save and Portal_Record_Notes (notes on collections, workbooks and library playbooks), Choices_View (answer sets).
    Safe to run again.
*/
SET NOCOUNT ON;
GO

---------------------------------------------------------------------------------------------- answer sets and other keywords
DECLARE @Sys nvarchar(20) = CFG.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = CFG.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
DECLARE @kw TABLE (Cat nvarchar(50), Name nvarchar(50), Descr nvarchar(50), Ord int, Val real, Detail bit, Field nvarchar(200));
INSERT @kw VALUES
    ('ResponseSet_YesNo',      'Yes',                  NULL,                                   1, 100,  0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_YesNo',      'Partly',               NULL,                                   2, 50,   1, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_YesNo',      'No',                   NULL,                                   3, 0,    0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Document',   'Provided',             NULL,                                   1, 100,  0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Document',   'In draft',             NULL,                                   2, 50,   1, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Document',   'Not available',        NULL,                                   3, 0,    0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Measured',   'Meets the target',     NULL,                                   1, 100,  0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Measured',   'Close to the target',  NULL,                                   2, 50,   1, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Measured',   'Outside the target',   NULL,                                   3, 0,    1, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Answered',   'Answered',             'Text or date answer',                  1, 100,  0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Action',     'Done',                 'The system step has finished',         1, 100,  0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Action',     'Running',              'The system step is running',           2, 50,   0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Action',     'Queued',               'Waiting in the task queue',            3, 25,   0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Action',     'Failed',               'The step stopped with an error',       4, 0,    1, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Review',     'Accepted',             'Checked and accepted as shown',        1, 100,  0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Review',     'Accepted with notes',  'Accepted; see the note',               2, 75,   1, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Review',     'Changes requested',    'Needs correcting first',               3, 0,    1, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Mapped',     'Mapped',               'Column named in the note',             1, 100,  1, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Mapped',     'Not in the file',      'The client cannot supply it',          2, 0,    0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Approval',   'Approved',             'Signed off',                           1, 100,  0, 'Questions_Responses.pbqrResponse'),
    ('ResponseSet_Approval',   'Not yet',              'Not signed off yet',                   2, 0,    1, 'Questions_Responses.pbqrResponse'),
    ('InclusionBasis',         'Risk treatment',       'Selected to treat an assessed risk',   1, NULL, NULL, 'PlayBooks_Collection_Questions.pbqInclusionBasis'),
    ('InclusionBasis',         'Legal or regulatory',  'Required by law or regulation',        2, NULL, NULL, 'PlayBooks_Collection_Questions.pbqInclusionBasis'),
    ('InclusionBasis',         'Contractual',          'Required by a contract or customer',   3, NULL, NULL, 'PlayBooks_Collection_Questions.pbqInclusionBasis'),
    ('InclusionBasis',         'Business requirement', 'Required by the organisation''s needs', 4, NULL, NULL, 'PlayBooks_Collection_Questions.pbqInclusionBasis'),
    ('InclusionBasis',         'Best practice',        'Adopted as good practice',             5, NULL, NULL, 'PlayBooks_Collection_Questions.pbqInclusionBasis');
INSERT INTO CFG.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, kRequiresDetail, Created, CreatedBy)
SELECT @Sys, @Active, k.Field, k.Cat, k.Name, k.Descr, k.Ord, k.Val, k.Detail, GETDATE(), 'System'
FROM   @kw k
WHERE  NOT EXISTS (SELECT 1 FROM CFG.Keywords x WHERE x.OrganisationsID = @Sys AND x.kCategoryName = k.Cat AND x.kName = k.Name);
PRINT CONCAT('Keywords added: ', @@ROWCOUNT);
GO

---------------------------------------------------------------------------------------------- permissions
MERGE CFG.Security_Permissions AS t
USING (VALUES
    ('Collection_Manage',                '*',              'OrgAdmin',    NULL),
    ('Collection_Manage',                'LISTBASES',      'Any',         NULL),
    ('Notes_Save',                       'Collection',     'Write',       NULL),
    ('Notes_Save',                       'Workbook',       'Write',       NULL),
    ('Playbooks_Library_Catalog_Manage', 'CopyC2W',        'OrgAdmin',    NULL),
    ('Playbooks_Library_Catalog_Manage', 'CopyL2C',        'OrgAdmin',    NULL),
    ('Playbooks_Library_Catalog_Manage', 'ListCategories', 'Any',         NULL),
    ('Playbooks_Library_Catalog_Manage', 'ListSections',   'Any',         NULL),
    ('Playbooks_Library_Catalog_Manage', 'REFRESH',        'PortalAdmin', NULL),
    ('Playbooks_Library_Catalog_Manage', 'SETTITLE',       'OrgAdmin',    NULL),
    ('Workbooks_Answer_Manage',          '*',              'Write',       NULL),
    ('Workbooks_Answer_Value',           '*',              'Write',       NULL)
) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy)
                      VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'System');
PRINT CONCAT('Permissions added: ', @@ROWCOUNT);
GO

---------------------------------------------------------------------------------------------- Library_CanSeeContent
-- a library playbook's content is shown to its publisher, to organisations holding a copy, and to anyone for a free
-- published playbook; a priced playbook's questions are not given away before it is bought
CREATE OR ALTER FUNCTION CFG.Library_CanSeeContent (@inLibraryID nvarchar(20))
RETURNS bit
AS
--[Version 1.0  01/11/26  Rab / Claude
BEGIN
    DECLARE @Org nvarchar(20) = CAST(SESSION_CONTEXT(N'CFG.OrgID') AS nvarchar(20));
    IF @Org IS NULL RETURN 0;
    IF EXISTS (SELECT 1 FROM CFG.Playbooks_Library WHERE Playbooks_LibraryID = @inLibraryID
               AND (OrganisationsID = @Org
                    OR (ISNULL(pbListingStatus, 'Published') = 'Published'
                        AND ISNULL(pbDownloadPrice, 0) = 0 AND ISNULL(pbExecutionPrice, 0) = 0 AND ISNULL(pbUpgradePrice, 0) = 0)))
        RETURN 1;
    IF EXISTS (SELECT 1 FROM CFG.Playbooks_Collection WHERE OrganisationsID = @Org AND Playbooks_LibraryID = @inLibraryID) RETURN 1;
    RETURN 0;
END
GO

---------------------------------------------------------------------------------------------- Playbooks_Library_Catalog_Manage
---------------------------------------------------------------------------------------------- copy procedure v2.0 (CopyL2C keeps the answer's keyword link)
CREATE OR ALTER PROCEDURE CFG.Playbooks_Library_Catalog_Manage (
        @inCmd      varchar(20),
        @inParm1        varchar(20)   = null,   -- REFRESH: n/a | CopyL2C: Playbooks_LibraryID | CopyC2W, List*: Playbooks_CollectionID
        @inParm2        varchar(100)  = null,   -- CopyL2C: target organisation (OrganisationsID or '/Name') | CopyC2W: workbook name
        @inParm3        varchar(60)   = null,   -- CopyL2C: collection name (defaults to the library pbName)
        @inDueDate      datetime      = null,   -- CopyC2W: workbook due date
        @inSections     varchar(1000) = null,   -- CopyC2W: comma-separated section codes / names      (null = no section filter)
        @inCategories   varchar(1000) = null,   -- CopyC2W: comma-separated category names            (null = no category filter)
        @inReferences   varchar(4000) = null,   -- CopyC2W: comma-separated question references       (null = no reference filter)
        @inTitle        varchar(100)  = null,   -- CopyL2C / SETTITLE: collection title (CopyL2C default = collection name)
        @inExcludeReferences varchar(4000) = null,  -- CopyC2W: question references answered Not applicable with the reason
        @inExclusionReason   varchar(4000) = null,  -- CopyC2W: why they are left out (required with exclusions)
        @inStartDate    datetime      = null    -- CopyC2W: when the workbook starts (AssignedDate; default now)
)
as

/*----------  testing code
    select * from CFG.Playbooks_Library_Catalog
    select * from CFG.Playbooks_Collection
    select * from CFG.Workbooks

    exec CFG.Playbooks_Library_Catalog_Manage   'REFRESH'

    exec CFG.Playbooks_Library_Catalog_Manage   'CopyL2C',  'TZJ4U541826002', '/ACEDemo'

    exec CFG.Playbooks_Library_Catalog_Manage   'CopyC2W',  'TZJ4U595082421', 'ISO 27001 Readiness 2026', @inDueDate = '2026-12-31'

    exec CFG.Playbooks_Library_Catalog_Manage   'ListSections', 'TZJ4U595082421'

    exec CFG.Playbooks_Library_Catalog_Manage   'CopyC2W',  'TZJ4U595082421', 'People and physical review', @inSections = 'A.6, A.7'

    exec CFG.Playbooks_Library_Catalog_Manage   'ListCategories', 'TZJ4U595082421'

    exec CFG.Playbooks_Library_Catalog_Manage   'CopyC2W',  'TZJ4U595082421', 'Access controls', @inReferences = 'A.5.15, A.5.16, A.5.17, A.5.18, A.8.2, A.8.5'
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/01/23    Rab             Initial release version
--[1.1              31/10/26    Rab / Claude    CopyL2C: target organisation parameter, remapped question IDs,
--[                                             no longer clears other Collections, copies pbqQuestionPlain
--[1.2              31/10/26    Rab / Claude    CopyL2C records Playbooks_LibraryID on the collection.
--[                                             CopyC2W: builds a workbook for the collection's organisation,
--[                                             no longer clears other Workbooks or uses hard-coded IDs
--[1.3              31/10/26    Rab / Claude    CopyC2W: @inSections tailors a workbook to chosen sections
--[                                             (recorded in Workbooks.SectionFilter). New ListSections command.
--[1.4              31/10/26    Rab / Claude    CopyC2W: @inCategories and @inReferences filters (AND across lists,
--[                                             OR within a list), recorded on the workbook. New ListCategories command.
--[1.5              31/10/26    Rab / Claude    CopyL2C copies pbqrScore to the collection responses.
--[1.6              01/11/26    Rab / Claude    CopyC2W copies the question's group (GroupsID) onto the workbook.
--[1.7              01/11/26    Rab / Claude    CopyL2C copies pbqGroupName, creates missing default groups and
--[                                             assigns each collection question to its default group.
--[1.8              01/11/26    Rab / Claude    Collection title (pbTitle) on CopyL2C and SETTITLE. CopyC2W: @inExcludeReferences
--[                                             with a recorded reason, @inStartDate for scheduled workbooks.
--[1.9              01/11/26    Rab / Claude    CopyC2W: excluded questions stay in the workbook, answered Not applicable
--[                                             with the exclusion reason (complete Statement of Applicability).
--[2.0              01/11/26    Rab / Claude    CopyL2C copies the answer's keyword link (pbqrKeywordsID).


---- security check (CFG.Security_Permissions; portal connections only)
declare @SecError varchar(400) = CFG.Session_Check('Playbooks_Library_Catalog_Manage', @inCmd,
        case when @inCmd = 'CopyL2C' then CFG.Session_OrgOf('Org', @inParm2)
             when @inCmd in ('CopyC2W', 'SETTITLE', 'ListSections', 'ListCategories') then CFG.Session_OrgOf('Collection', @inParm1) end, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END

-- (CFGC: no library store, so Athena-CE's purchase check is not here)
set nocount on

declare     @Cmd                        varchar(20),
            @LibraryItemID              varchar(20),
            @Item_CollectionID          varchar(20),
            @Item_WorkbookID            varchar(20),
            @TargetOrgID                varchar(20),
            @CollectionName             varchar(60),
            @CollectionVersion          varchar(10),
            @WorkbookName               varchar(100),
            @TotalQuestions             int,
            @Now                        datetime        = getdate()

select      @Cmd                    =   @inCmd,
            @LibraryItemID          =   @inParm1

---------------------------------------------------------------------------------------------------------------------- REFRESH
if  @Cmd    =   'REFRESH'  BEGIN  ---- Refresh the Library Catalog

    delete CFG.Playbooks_Library_Catalog

    insert into CFG.Playbooks_Library_Catalog
            (pbCmdID,           pbNewName,          Playbooks_LibraryID,        StatusID,
            pbname,             pbVersion,          pbDescription,
            pbQuestionsTotal,   pbResponsesTotal,   pbCategoriesTotal,              pbWorkflowsTotal
            )
    select  'pbCmdID'               =   cast(null as varchar(20)),
            'pbNewName'             =   trim(pbName) + ' New',
            Playbooks_LibraryID,
            StatusID,
            pbName,
            pbVersion,
            pbDescription,
            'pbQuestionsTotal'      =   (select count(*)  from CFG.Playbooks_Library_Questions pbq where pb.Playbooks_LibraryID =   pbq.Playbooks_LibraryID),
            'pbResponsesTotal'      =   cast( 0 as int),
            'pbCategoriesTotal'     =   cast( 0 as int),
            'pbWorkflowsTotal'      =   cast( 0 as int)

    from    CFG.Playbooks_Library pb

END ------Refresh the Library Catalog


---------------------------------------------------------------------------------------------------------------------- CopyL2C
if  @Cmd    =   'CopyL2C'  BEGIN  ----Library to Collection

    set xact_abort on

    if @LibraryItemID is null or @inParm2 is null BEGIN
        raiserror('CopyL2C needs a Playbooks_LibraryID and a target organisation (OrganisationsID or /Name).', 16, 1)
        return 1
    END

    select  @TargetOrgID    =   CFG.GETOrganisationID('GETID', @inParm2)
    if @TargetOrgID is null BEGIN
        raiserror('Target organisation %s not found.', 16, 1, @inParm2)
        return 1
    END

    select  @CollectionName     =   coalesce(@inParm3, pbName),
            @CollectionVersion  =   pbVersion
    from    CFG.Playbooks_Library
    where   Playbooks_LibraryID =   @LibraryItemID

    if @CollectionVersion is null BEGIN
        raiserror('Library playbook %s not found.', 16, 1, @LibraryItemID)
        return 1
    END

    if exists ( select 1 from CFG.Playbooks_Collection
                where OrganisationsID = @TargetOrgID and pbName = @CollectionName and pbVersion = @CollectionVersion ) BEGIN
        raiserror('Organisation %s already has a collection named "%s" version %s.', 16, 1, @inParm2, @CollectionName, @CollectionVersion)
        return 1
    END

    BEGIN TRAN

        ------------------------------------------------------------------------default groups for the organisation (if missing)
        insert into CFG.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
        select      k.StatusID, @TargetOrgID, k.kName, k.kDescription, @Now, 'System'
        from        CFG.Keywords k
        where       k.OrganisationsID   =   CFG.GETOrganisationID('GETID', '/System')
        and         k.kCategoryName     =   'DefaultGroup'
        and         not exists (select 1 from CFG.Groups g where g.OrganisationsID = @TargetOrgID and g.gName = k.kName)
        order by    k.kOrder

        ------------------------------------------------------------------------Playbooks_Collection (ID set by trigger)
        insert into CFG.Playbooks_Collection
                    (   StatusID,       OrganisationsID,    pbName,             pbVersion,      pbDescription,
                        Playbooks_LibraryID,                pbTitle,            Created,        CreatedBy )
        select          StatusID,       @TargetOrgID,       @CollectionName,    pbVersion,      pbDescription,
                        Playbooks_LibraryID,                coalesce(nullif(trim(@inTitle), ''), @CollectionName),
                                                                                @Now,           'System'
        from        CFG.Playbooks_Library
        where       Playbooks_LibraryID     =   @LibraryItemID

        select      @Item_CollectionID      =   Playbooks_CollectionID
        from        CFG.Playbooks_Collection
        where       OrganisationsID =   @TargetOrgID
        and         pbName          =   @CollectionName
        and         pbVersion       =   @CollectionVersion

        ------------------------------------------------------------------------PlayBooks_Collection_Questions
        insert into CFG.PlayBooks_Collection_Questions
                    (   StatusID,       Playbooks_CollectionID,     pbqSection,     pbqSubSection,      pbqQOrder,
                        pbqQNumber,     pbqQuestion,                pbqQuestionDescription,             pbqQuestionPlain,
                        pbqGroupName,   GroupsID,
                        Created,        CreatedBy )
        select          lq.StatusID,    @Item_CollectionID,         lq.pbqSection,  lq.pbqSubSection,   lq.pbqQOrder,
                        lq.pbqQNumber,  lq.pbqQuestion,             lq.pbqQuestionDescription,          lq.pbqQuestionPlain,
                        lq.pbqGroupName,
                        ( select g.GroupsID from CFG.Groups g where g.OrganisationsID = @TargetOrgID and g.gName = lq.pbqGroupName ),
                        @Now,           'System'
        from        CFG.PlayBooks_Library_Questions lq
        where       lq.Playbooks_LibraryID  =   @LibraryItemID
        order by    pbqQOrder

        ------------------------------------------------------------------------map library question -> collection question
        declare @Map table ( LibraryQuestionID varchar(20) primary key, CollectionQuestionID varchar(20) not null )

        insert into @Map
        select      lq.PlayBooks_Library_QuestionsID, cq.PlayBooks_Collection_QuestionsID
        from        CFG.PlayBooks_Library_Questions     lq
        join        CFG.PlayBooks_Collection_Questions  cq
                on  cq.Playbooks_CollectionID   =   @Item_CollectionID
                and cq.pbqSection               =   lq.pbqSection
                and cq.pbqQOrder                =   lq.pbqQOrder
                and cq.pbqQNumber               =   lq.pbqQNumber
                and cq.pbqQuestion              =   lq.pbqQuestion
        where       lq.Playbooks_LibraryID      =   @LibraryItemID

        if (select count(*) from @Map) <> (select count(*) from CFG.PlayBooks_Library_Questions where Playbooks_LibraryID = @LibraryItemID) BEGIN
            rollback
            raiserror('Could not map every library question to its collection copy - nothing copied.', 16, 1)
            return 1
        END

        ------------------------------------------------------------------------PlayBooks_Collection_Questions_Responses
        insert into CFG.PlayBooks_Collection_Questions_Responses
                    (   StatusID,       PlayBooks_Collection_QuestionsID,   pbqrOrder,      pbqrResponse,
                        pbqrIsRequired, pbqrScore,      pbqrKeywordsID,     Created,        CreatedBy )
        select          r.StatusID,     m.CollectionQuestionID,             r.pbqrOrder,    r.pbqrResponse,
                        r.pbqrIsRequired, r.pbqrScore,  r.pbqrKeywordsID,   @Now,           'System'
        from        CFG.PlayBooks_Library_Questions_Responses r
        join        @Map m  on  m.LibraryQuestionID = r.PlayBooks_Library_QuestionsID

        ------------------------------------------------------------------------PlayBooks_Collection_Questions_Categories
        insert into CFG.PlayBooks_Collection_Questions_Categories
                    (   StatusID,       OrganisationsID,    PlayBooks_Collection_QuestionsID,   pbqcCategoryName,
                        Created,        CreatedBy )
        select          c.StatusID,     @TargetOrgID,       m.CollectionQuestionID,             c.pbqcCategoryName,
                        @Now,           'System'
        from        CFG.PlayBooks_Library_Questions_Categories c
        join        @Map m  on  m.LibraryQuestionID = c.PlayBooks_Library_QuestionsID

        ------------------------------------------------------------------------PlayBooks_Collection_Questions_Workflows
        insert into CFG.PlayBooks_Collection_Questions_Workflows
                    (   StatusID,       OrganisationsID,    PlayBooks_Collection_QuestionsID,   pbqwResponsible,
                        pbqwAccountable, pbqwCommunicated,  pbqwInformed,
                        Created,        CreatedBy )
        select          w.StatusID,     @TargetOrgID,       m.CollectionQuestionID,             w.pbqwResponsible,
                        w.pbqwAccountable, w.pbqwCommunicated, w.pbqwInformed,
                        @Now,           'System'
        from        CFG.PlayBooks_Library_Questions_Workflows w
        join        @Map m  on  m.LibraryQuestionID = w.PlayBooks_Library_QuestionsID

    COMMIT

    select  Playbooks_CollectionID  =   @Item_CollectionID,
            OrganisationsID         =   @TargetOrgID,
            pbName                  =   @CollectionName,
            pbVersion               =   @CollectionVersion,
            Questions               =   (select count(*) from @Map),
            Responses               =   (select count(*) from CFG.PlayBooks_Collection_Questions_Responses  x join @Map m on m.CollectionQuestionID = x.PlayBooks_Collection_QuestionsID),
            Categories              =   (select count(*) from CFG.PlayBooks_Collection_Questions_Categories x join @Map m on m.CollectionQuestionID = x.PlayBooks_Collection_QuestionsID),
            Workflows               =   (select count(*) from CFG.PlayBooks_Collection_Questions_Workflows  x join @Map m on m.CollectionQuestionID = x.PlayBooks_Collection_QuestionsID)

END ----Library to Collection

---------------------------------------------------------------------------------------------------------------------- ListSections
if  @Cmd    =   'ListSections'  BEGIN  ----Sections available for tailoring a workbook

    select      SectionCode     =   left(pbqSection, charindex(' ', pbqSection + ' ') - 1),
                pbqSection,
                Questions       =   count(*)
    from        CFG.PlayBooks_Collection_Questions
    where       Playbooks_CollectionID  =   @inParm1
    group by    pbqSection
    order by    min(pbqQOrder)

END ----Sections

---------------------------------------------------------------------------------------------------------------------- SETTITLE
if  @Cmd    =   'SETTITLE'  BEGIN  ----Collection title
    if not exists (select 1 from CFG.Playbooks_Collection where Playbooks_CollectionID = @inParm1) BEGIN
        raiserror('Collection %s not found.', 16, 1, @inParm1); return 1;
    END
    if isnull(trim(@inTitle), '') = '' BEGIN raiserror('@inTitle is required.', 16, 1); return 1; END
    update  CFG.Playbooks_Collection
    set     pbTitle = trim(@inTitle), Modified = @Now, ModifiedBy = 'System'
    where   Playbooks_CollectionID = @inParm1
    select  Playbooks_CollectionID, pbTitle, pbName, pbVersion from CFG.Playbooks_Collection where Playbooks_CollectionID = @inParm1
END ----Collection title
---------------------------------------------------------------------------------------------------------------------- ListCategories
if  @Cmd    =   'ListCategories'  BEGIN  ----Categories available for tailoring a workbook

    select      c.pbqcCategoryName,
                Questions       =   count(*)
    from        CFG.PlayBooks_Collection_Questions              q
    join        CFG.PlayBooks_Collection_Questions_Categories   c   on  c.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID
    where       q.Playbooks_CollectionID    =   @inParm1
    group by    c.pbqcCategoryName
    order by    min(q.pbqQOrder)

END ----Categories

---------------------------------------------------------------------------------------------------------------------- CopyC2W
if  @Cmd    =   'CopyC2W'  BEGIN  ----Collection to Workbook

    set xact_abort on

    select  @Item_CollectionID  =   @inParm1

    if @Item_CollectionID is null BEGIN
        raiserror('CopyC2W needs a Playbooks_CollectionID.', 16, 1)
        return 1
    END

    select  @TargetOrgID        =   OrganisationsID,
            @WorkbookName       =   coalesce(@inParm2, left(pbName, 49) + ' ' + convert(char(10), @Now, 23))
    from    CFG.Playbooks_Collection
    where   Playbooks_CollectionID  =   @Item_CollectionID

    if @TargetOrgID is null BEGIN
        raiserror('Collection %s not found.', 16, 1, @Item_CollectionID)
        return 1
    END

    if len(@WorkbookName) > 60 BEGIN
        raiserror('Workbook name must be 60 characters or fewer.', 16, 1)
        return 1
    END

    if exists ( select 1 from CFG.Workbooks
                where PlayBooks_CollectionID = @Item_CollectionID and OrganisationsID = @TargetOrgID and WorkBookName = @WorkbookName ) BEGIN
        raiserror('A workbook named "%s" already exists for this collection.', 16, 1, @WorkbookName)
        return 1
    END

    ------------------------------------------------------------------------choose questions
    -- S = section (code or full name), C = category name, R = question reference (pbqQNumber)
    declare @Wanted     table ( Kind char(1), Token varchar(200), Ord int, primary key (Kind, Token) )
    declare @Q          table ( QuestionID nvarchar(20) primary key, Section varchar(60), SectionCode varchar(60), Reference varchar(10), QOrder int )
    declare @QCat       table ( QuestionID nvarchar(20), Category varchar(4000) )
    declare @Selected   table ( QuestionID nvarchar(20) primary key )
    declare @Unknown            varchar(4000),
            @SectionFilter      varchar(1000),
            @CategoryFilter     varchar(1000),
            @ReferenceFilter    varchar(4000)

    insert into @Wanted
    select  'S', trim(value), min(ordinal) from string_split(@inSections,   ',', 1) where trim(value) <> '' group by trim(value)
    union all
    select  'C', trim(value), min(ordinal) from string_split(@inCategories, ',', 1) where trim(value) <> '' group by trim(value)
    union all
    select  'R', trim(value), min(ordinal) from string_split(@inReferences, ',', 1) where trim(value) <> '' group by trim(value)

    insert into @Q
    select  PlayBooks_Collection_QuestionsID, pbqSection, left(pbqSection, charindex(' ', pbqSection + ' ') - 1), pbqQNumber, pbqQOrder
    from    CFG.PlayBooks_Collection_Questions
    where   Playbooks_CollectionID  =   @Item_CollectionID

    insert into @QCat
    select  c.PlayBooks_Collection_QuestionsID, c.pbqcCategoryName
    from    CFG.PlayBooks_Collection_Questions_Categories c
    join    @Q q on q.QuestionID = c.PlayBooks_Collection_QuestionsID

    -- every entry must match something in this collection
    select  @Unknown    =   string_agg(  case w.Kind when 'S' then 'section ' when 'C' then 'category ' else 'reference ' end + w.Token, ', ')
                            within group (order by w.Kind desc, w.Ord)
    from    @Wanted w
    where   ( w.Kind = 'S' and not exists (select 1 from @Q    q where w.Token in (q.Section, q.SectionCode)) )
    or      ( w.Kind = 'C' and not exists (select 1 from @QCat c where c.Category  = w.Token) )
    or      ( w.Kind = 'R' and not exists (select 1 from @Q    q where q.Reference = w.Token) )

    if @Unknown is not null BEGIN
        raiserror('Not found in collection %s: %s. Use ListSections / ListCategories to see what is available.', 16, 1, @Item_CollectionID, @Unknown)
        return 1
    END

    -- OR within a list, AND across the lists supplied
    insert into @Selected
    select  q.QuestionID
    from    @Q q
    where   ( not exists (select 1 from @Wanted where Kind = 'S')
              or exists  (select 1 from @Wanted w where w.Kind = 'S' and w.Token in (q.Section, q.SectionCode)) )
    and     ( not exists (select 1 from @Wanted where Kind = 'C')
              or exists  (select 1 from @Wanted w join @QCat c on c.Category = w.Token where w.Kind = 'C' and c.QuestionID = q.QuestionID) )
    and     ( not exists (select 1 from @Wanted where Kind = 'R')
              or exists  (select 1 from @Wanted w where w.Kind = 'R' and w.Token = q.Reference) )

    select  @SectionFilter      =   string_agg(case when Kind = 'S' then Token end, ', ') within group (order by Ord),
            @CategoryFilter     =   string_agg(case when Kind = 'C' then Token end, ', ') within group (order by Ord),
            @ReferenceFilter    =   string_agg(case when Kind = 'R' then Token end, ', ') within group (order by Ord)
    from    @Wanted

    ------------------------------------------------------------------------exclusions (applied after the filters above)
    declare @Excluded table ( Token varchar(10) primary key, Ord int )
    declare @ExcludeFilter varchar(4000)

    insert into @Excluded
    select  trim(value), min(ordinal) from string_split(@inExcludeReferences, ',', 1) where trim(value) <> '' group by trim(value)

    if exists (select 1 from @Excluded) BEGIN
        if isnull(trim(@inExclusionReason), '') = '' BEGIN
            raiserror('Give @inExclusionReason when excluding questions (it is kept with the workbook, e.g. for the Statement of Applicability).', 16, 1); return 1;
        END
        select  @Unknown = string_agg(e.Token, ', ') within group (order by e.Ord)
        from    @Excluded e where not exists (select 1 from @Q q where q.Reference = e.Token)
        if @Unknown is not null BEGIN
            raiserror('Excluded reference(s) not found in collection %s: %s.', 16, 1, @Item_CollectionID, @Unknown); return 1;
        END
        -- excluded questions stay in the workbook answered Not applicable, so they need that answer
        select  @Unknown = string_agg(e.Token, ', ') within group (order by e.Ord)
        from    @Excluded e join @Q q on q.Reference = e.Token
        where   not exists (select 1 from CFG.PlayBooks_Collection_Questions_Responses r
                            where r.PlayBooks_Collection_QuestionsID = q.QuestionID and r.pbqrResponse = 'Not applicable')
        if @Unknown is not null BEGIN
            raiserror('These cannot be excluded because they have no Not applicable answer (e.g. mandatory clauses): %s.', 16, 1, @Unknown); return 1;
        END
        select  @ExcludeFilter = string_agg(Token, ', ') within group (order by Ord) from @Excluded
    END

    select  @TotalQuestions     =   count(*)    from    @Selected
    if @TotalQuestions = 0 BEGIN
        if exists (select 1 from @Wanted)
            raiserror('No questions in collection %s match all of the filters supplied.', 16, 1, @Item_CollectionID)
        else
            raiserror('Collection %s has no questions.', 16, 1, @Item_CollectionID)
        return 1
    END

    BEGIN TRAN

        ------------------------------------------------------------------------Workbooks (ID set by trigger)
        insert into CFG.Workbooks
                    (   StatusID,           OrganisationsID,        Playbooks_LibraryID,        PlayBooks_CollectionID,
                        WorkBookName,       pbDescription,
                        AssignedDate,       DueDate,                CompletionDate,
                        TotalQuestions,     CompletedQuestions,
                        SectionFilter,      CategoryFilter,         ReferenceFilter,
                        ExcludeFilter,      ExclusionReason,
                        Created,            CreatedBy )
        select          StatusID,           OrganisationsID,        Playbooks_LibraryID,        Playbooks_CollectionID,
                        @WorkbookName,      pbDescription,
                        coalesce(@inStartDate, @Now),           @inDueDate,             null,
                        @TotalQuestions,    0,
                        @SectionFilter,     @CategoryFilter,        @ReferenceFilter,
                        @ExcludeFilter,     case when @ExcludeFilter is not null then trim(@inExclusionReason) end,
                        @Now,               'System'
        from        CFG.Playbooks_Collection
        where       Playbooks_CollectionID  =   @Item_CollectionID

        select      @Item_WorkbookID        =   WorkbooksID
        from        CFG.Workbooks
        where       PlayBooks_CollectionID  =   @Item_CollectionID
        and         OrganisationsID         =   @TargetOrgID
        and         WorkBookName            =   @WorkbookName

        ------------------------------------------------------------------------Workbooks_Assignments
        insert into CFG.Workbooks_Assignments
                    (   StatusID,           OrganisationsID,            WorkbooksID,            PlayBooks_Collection_QuestionsID,
                        pbqSection,         pbqSubSection,              pbqQNumber,             pbqQReference,
                        pbqQuestion,        pbqQuestionDescription,     pbqQuestionPlain,
                        Fileupload,         MultiAnswer,                ChoiceAnswer,           GroupsID,
                        Created,            CreatedBy )
        select          StatusID,           @TargetOrgID,               @Item_WorkbookID,       PlayBooks_Collection_QuestionsID,
                        pbqSection,         pbqSubSection,              pbqQOrder,              pbqQNumber,
                        pbqQuestion,        pbqQuestionDescription,     pbqQuestionPlain,
                        null,               null,                       null,                   q.GroupsID,
                        @Now,               'System'
        from        CFG.PlayBooks_Collection_Questions q
        join        @Selected s on s.QuestionID = q.PlayBooks_Collection_QuestionsID
        where       q.Playbooks_CollectionID  =   @Item_CollectionID
        order by    q.pbqQOrder

        ------------------------------------------------------------------------excluded questions: Not applicable with the reason
        update  a
        set     PlayBooks_Collection_Questions_ResponsesID  =   r.PlayBooks_Collection_Questions_ResponsesID,
                ChoiceAnswer                                =   r.pbqrResponse,
                AnswerComment                               =   trim(@inExclusionReason),
                AnsweredBy                                  =   'Tailoring',
                AnsweredDate                                =   @Now
        from    CFG.Workbooks_Assignments a
        join    @Excluded e on e.Token = a.pbqQReference
        join    CFG.PlayBooks_Collection_Questions_Responses r
                on  r.PlayBooks_Collection_QuestionsID = a.PlayBooks_Collection_QuestionsID and r.pbqrResponse = 'Not applicable'
        where   a.WorkbooksID = @Item_WorkbookID

        update  CFG.Workbooks
        set     CompletedQuestions = ( select count(*) from CFG.Workbooks_Assignments
                                       where WorkbooksID = @Item_WorkbookID and PlayBooks_Collection_Questions_ResponsesID is not null )
        where   WorkbooksID = @Item_WorkbookID

    COMMIT

    select  WorkbooksID             =   @Item_WorkbookID,
            OrganisationsID         =   @TargetOrgID,
            WorkBookName            =   @WorkbookName,
            DueDate                 =   @inDueDate,
            SectionFilter           =   @SectionFilter,
            CategoryFilter          =   @CategoryFilter,
            ReferenceFilter         =   @ReferenceFilter,
            Assignments             =   (select count(*) from CFG.Workbooks_Assignments where WorkbooksID = @Item_WorkbookID)

END ----Collection to Workbook

return 0
GO

---------------------------------------------------------------------------------------------- Collection_Manage
---------------------------------------------------------------------------------------------- procedure
CREATE OR ALTER PROCEDURE CFG.Collection_Manage (
        @inCmd              varchar(20),
        @inCollectionID     varchar(20)   = null,
        @inBasis            varchar(200)  = null,   -- comma list of InclusionBasis keywords
        @inJustification    varchar(1000) = null,
        @inSections         varchar(1000) = null,
        @inReferences       varchar(4000) = null,
        @inBy               varchar(20)   = 'System'
)
as

/*----------  testing code
    exec CFG.Collection_Manage 'LISTBASES'
    exec CFG.Collection_Manage 'SETJUSTIFICATION', @inCollectionID = 'TZKAI332583877', @inReferences = 'A.5.34',
         @inBasis = 'Legal or regulatory', @inJustification = 'UK GDPR and Data Protection Act 2018'
    exec CFG.Collection_Manage 'SETJUSTIFICATION', @inCollectionID = 'TZKAI332583877', @inSections = 'A.7',
         @inBasis = 'Risk treatment, Best practice', @inJustification = 'Protects the office holding client records'
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/11/26    Rab / Claude    Initial release


---- security check (CFG.Security_Permissions; portal connections only)
declare @SecError varchar(400) = CFG.Session_Check('Collection_Manage', @inCmd, CFG.Session_OrgOf('Collection', @inCollectionID), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if CFG.Session_IsPortal() = 1 set @inBy = left(CFG.Session_UserID(), 20)

set nocount on
set xact_abort on

declare     @Now        datetime    =   getdate(),
            @Unknown    varchar(4000),
            @Basis      varchar(200),
            @Rows       int

if @inCmd not in ('SETJUSTIFICATION', 'CLEARJUSTIFICATION', 'LISTBASES') BEGIN
    raiserror('Unknown command %s - use SETJUSTIFICATION, CLEARJUSTIFICATION or LISTBASES.', 16, 1, @inCmd); return 1;
END

if @inCmd = 'LISTBASES' BEGIN
    select  Basis = kName, Description = kDescription
    from    CFG.Keywords
    where   OrganisationsID = CFG.GETOrganisationID('GETID', '/System') and kCategoryName = 'InclusionBasis'
    order by kOrder
    return 0
END

if not exists (select 1 from CFG.Playbooks_Collection where Playbooks_CollectionID = @inCollectionID) BEGIN
    raiserror('Collection %s not found.', 16, 1, @inCollectionID); return 1;
END

---------------------------------------------------------------------------------------------- basis: validate and tidy
if @inCmd = 'SETJUSTIFICATION' BEGIN
    if @inBasis is null and @inJustification is null BEGIN
        raiserror('Give @inBasis and/or @inJustification.', 16, 1); return 1;
    END
    if @inBasis is not null BEGIN
        select  @Unknown = string_agg(trim(s.value), ', ')
        from    string_split(@inBasis, ',') s
        where   trim(s.value) <> ''
        and     not exists (select 1 from CFG.Keywords k
                            where k.OrganisationsID = CFG.GETOrganisationID('GETID', '/System') and k.kCategoryName = 'InclusionBasis'
                            and k.kName = trim(s.value))
        if @Unknown is not null BEGIN
            raiserror('Unknown inclusion basis: %s. Use LISTBASES to see the options.', 16, 1, @Unknown); return 1;
        END
        -- keyword spelling and order
        select  @Basis = string_agg(k.kName, ', ') within group (order by k.kOrder)
        from    CFG.Keywords k
        where   k.OrganisationsID = CFG.GETOrganisationID('GETID', '/System') and k.kCategoryName = 'InclusionBasis'
        and     exists (select 1 from string_split(@inBasis, ',') s where trim(s.value) = k.kName)
    END
END

---------------------------------------------------------------------------------------------- which questions
declare @Q      table ( QuestionID nvarchar(20) primary key, Section varchar(60), SectionCode varchar(60), Reference varchar(10) )
declare @Wanted table ( Kind char(1), Token varchar(200), Ord int, primary key (Kind, Token) )
declare @Hit    table ( QuestionID nvarchar(20) primary key )

insert into @Q
select  PlayBooks_Collection_QuestionsID, pbqSection, left(pbqSection, charindex(' ', pbqSection + ' ') - 1), pbqQNumber
from    CFG.PlayBooks_Collection_Questions
where   Playbooks_CollectionID = @inCollectionID

insert into @Wanted
select  'S', trim(value), min(ordinal) from string_split(@inSections,   ',', 1) where trim(value) <> '' group by trim(value)
union all
select  'R', trim(value), min(ordinal) from string_split(@inReferences, ',', 1) where trim(value) <> '' group by trim(value)

select  @Unknown    =   string_agg( case w.Kind when 'S' then 'section ' else 'reference ' end + w.Token, ', ')
                        within group (order by w.Kind desc, w.Ord)
from    @Wanted w
where   ( w.Kind = 'S' and not exists (select 1 from @Q q where w.Token in (q.Section, q.SectionCode)) )
or      ( w.Kind = 'R' and not exists (select 1 from @Q q where q.Reference = w.Token) )
if @Unknown is not null BEGIN raiserror('Not found in collection %s: %s.', 16, 1, @inCollectionID, @Unknown); return 1; END

insert into @Hit
select  q.QuestionID
from    @Q q
where   ( not exists (select 1 from @Wanted where Kind = 'S')
          or exists  (select 1 from @Wanted w where w.Kind = 'S' and w.Token in (q.Section, q.SectionCode)) )
and     ( not exists (select 1 from @Wanted where Kind = 'R')
          or exists  (select 1 from @Wanted w where w.Kind = 'R' and w.Token = q.Reference) )

if not exists (select 1 from @Hit) BEGIN raiserror('No questions match all of the filters supplied.', 16, 1); return 1; END

---------------------------------------------------------------------------------------------- update
if @inCmd = 'SETJUSTIFICATION'
    update  q
    set     pbqInclusionBasis           =   coalesce(@Basis, q.pbqInclusionBasis),
            pbqInclusionJustification   =   coalesce(nullif(trim(@inJustification), ''), q.pbqInclusionJustification),
            Modified = @Now, ModifiedBy = @inBy
    from    CFG.PlayBooks_Collection_Questions q join @Hit h on h.QuestionID = q.PlayBooks_Collection_QuestionsID
else
    update  q
    set     pbqInclusionBasis = null, pbqInclusionJustification = null, Modified = @Now, ModifiedBy = @inBy
    from    CFG.PlayBooks_Collection_Questions q join @Hit h on h.QuestionID = q.PlayBooks_Collection_QuestionsID
select @Rows = @@rowcount

select  Updated = @Rows, Basis = @Basis, Justification = nullif(trim(@inJustification), ''),
        Refs = ( select string_agg(q.Reference, ', ') within group (order by q.Reference) from @Q q join @Hit h on h.QuestionID = q.QuestionID )
return 0
GO

---------------------------------------------------------------------------------------------- Workbooks_Answer_Manage
CREATE OR ALTER PROCEDURE CFG.Workbooks_Answer_Manage (
        @inCmd          varchar(20),                -- ANSWER | CLEAR
        @inAssignmentID varchar(20)   = null,       -- Workbooks_AssignmentsID
        @inWorkbookID   varchar(20)   = null,       -- or WorkbooksID + question reference
        @inReference    varchar(10)   = null,
        @inResponse     varchar(400)  = null,       -- ANSWER: PlayBooks_Collection_Questions_ResponsesID or response text
        @inComment      varchar(4000) = null,       -- NULL = keep current, '' = clear
        @inEvidence     varchar(600)  = null,       -- NULL = keep current, '' = clear
        @inAnsweredBy   varchar(60)   = null
)
as

/*----------  testing code
    exec CFG.Workbooks_Answer_Manage 'ANSWER', @inWorkbookID = 'TZJ4V020736111', @inReference = 'A.8.5',
         @inResponse = 'Partially implemented', @inComment = 'MFA on M365; not yet on VPN', @inAnsweredBy = 'demo@acedemo'

    exec CFG.Workbooks_Answer_Manage 'CLEAR',  @inWorkbookID = 'TZJ4V020736111', @inReference = 'A.8.5', @inAnsweredBy = 'demo@acedemo'

    select * from CFG.Workbooks_Answers_View where WorkbooksID = 'TZJ4V020736111'
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              31/10/26    Rab / Claude    Initial release


---- security check (CFG.Security_Permissions; portal connections only)
declare @SecError varchar(400) = CFG.Session_Check('Workbooks_Answer_Manage', @inCmd,
        coalesce(CFG.Session_OrgOf('Assignment', @inAssignmentID), CFG.Session_OrgOf('Workbook', @inWorkbookID)), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if CFG.Session_IsPortal() = 1 set @inAnsweredBy = CFG.Session_UserID()

set nocount on
set xact_abort on

declare     @AssignmentID       varchar(20),
            @WorkbookID         varchar(20),
            @QuestionID         nvarchar(20),
            @Reference          varchar(10),
            @ResponseID         nvarchar(20),
            @ResponseText       varchar(400),
            @IsRequired         varchar(20),
            @Comment            varchar(4000),
            @Evidence           varchar(600),
            @Total              int,
            @Completed          int,
            @Now                datetime        =   getdate()

---------------------------------------------------------------------------------------------------------------------- find the assignment
select      @AssignmentID   =   Workbooks_AssignmentsID,
            @WorkbookID     =   WorkbooksID,
            @QuestionID     =   PlayBooks_Collection_QuestionsID,
            @Reference      =   pbqQReference,
            @Comment        =   AnswerComment,
            @Evidence       =   Fileupload
from        CFG.Workbooks_Assignments
where       (   @inAssignmentID is not null and Workbooks_AssignmentsID = @inAssignmentID )
or          (   @inAssignmentID is null     and WorkbooksID = @inWorkbookID and pbqQReference = @inReference )

if @AssignmentID is null BEGIN
    raiserror('Workbook question not found - pass @inAssignmentID, or @inWorkbookID and @inReference.', 16, 1)
    return 1
END

if @inAnsweredBy is null or trim(@inAnsweredBy) = '' BEGIN
    raiserror('@inAnsweredBy is required.', 16, 1)
    return 1
END

---------------------------------------------------------------------------------------------------------------------- ANSWER
if  @inCmd  =   'ANSWER'  BEGIN

    select      @ResponseID     =   PlayBooks_Collection_Questions_ResponsesID,
                @ResponseText   =   pbqrResponse,
                @IsRequired     =   pbqrIsRequired
    from        CFG.PlayBooks_Collection_Questions_Responses
    where       PlayBooks_Collection_QuestionsID    =   @QuestionID
    and         (   PlayBooks_Collection_Questions_ResponsesID = @inResponse or pbqrResponse = @inResponse )

    if @ResponseID is null BEGIN
        declare @Allowed varchar(2000) = ( select string_agg(pbqrResponse, ', ') within group (order by pbqrOrder)
                                           from   CFG.PlayBooks_Collection_Questions_Responses
                                           where  PlayBooks_Collection_QuestionsID = @QuestionID )
        raiserror('"%s" is not a response for question %s. Allowed: %s.', 16, 1, @inResponse, @Reference, @Allowed)
        return 1
    END

    select  @Comment    =   nullif(trim(coalesce(@inComment,  @Comment)),  ''),
            @Evidence   =   nullif(trim(coalesce(@inEvidence, @Evidence)), '')

    if @IsRequired = 'Yes' and @Comment is null and @Evidence is null BEGIN
        raiserror('"%s" on question %s needs a comment or evidence.', 16, 1, @ResponseText, @Reference)
        return 1
    END

    BEGIN TRAN
        update  CFG.Workbooks_Assignments
        set     PlayBooks_Collection_Questions_ResponsesID  =   @ResponseID,
                ChoiceAnswer                                =   @ResponseText,
                AnswerComment                               =   @Comment,
                Fileupload                                  =   @Evidence,
                AnsweredBy                                  =   @inAnsweredBy,
                AnsweredDate                                =   @Now,
                Modified                                    =   @Now,
                ModifiedBy                                  =   left(@inAnsweredBy, 20)
        where   Workbooks_AssignmentsID                     =   @AssignmentID
END

---------------------------------------------------------------------------------------------------------------------- CLEAR
else if @inCmd  =   'CLEAR'  BEGIN

    BEGIN TRAN
        update  CFG.Workbooks_Assignments
        set     PlayBooks_Collection_Questions_ResponsesID  =   null,
                ChoiceAnswer                                =   null,
                AnswerComment                               =   null,
                Fileupload                                  =   null,
                AnsweredBy                                  =   null,
                AnsweredDate                                =   null,
                Modified                                    =   @Now,
                ModifiedBy                                  =   left(@inAnsweredBy, 20)
        where   Workbooks_AssignmentsID                     =   @AssignmentID
END

else BEGIN
    raiserror('Unknown command %s - use ANSWER or CLEAR.', 16, 1, @inCmd)
    return 1
END

---------------------------------------------------------------------------------------------------------------------- workbook progress
    select  @Total      =   count(*),
            @Completed  =   sum(case when PlayBooks_Collection_Questions_ResponsesID is null then 0 else 1 end)
    from    CFG.Workbooks_Assignments
    where   WorkbooksID =   @WorkbookID

    update  CFG.Workbooks
    set     CompletedQuestions  =   @Completed,
            CompletionDate      =   case when @Completed = @Total then coalesce(CompletionDate, @Now) end,
            Modified            =   @Now,
            ModifiedBy          =   left(@inAnsweredBy, 20)
    where   WorkbooksID         =   @WorkbookID
    and     (   isnull(CompletedQuestions, -1) <> @Completed
             or ( CompletionDate is null     and @Completed =  @Total )
             or ( CompletionDate is not null and @Completed <> @Total ) )

COMMIT

select  Workbooks_AssignmentsID =   @AssignmentID,
        pbqQReference           =   @Reference,
        Answer                  =   (select ChoiceAnswer from CFG.Workbooks_Assignments where Workbooks_AssignmentsID = @AssignmentID),
        CompletedQuestions      =   @Completed,
        TotalQuestions          =   @Total

return 0
GO

---------------------------------------------------------------------------------------------- Workbooks_Question_Rules_View
---------------------------------------------------------------------------------------------- rules for a workbook question
CREATE OR ALTER VIEW CFG.Workbooks_Question_Rules_View
as
select      a.OrganisationsID,
            a.WorkbooksID,
            a.Workbooks_AssignmentsID,
            Reference           =   a.pbqQReference,
            AnswerType          =   isnull(r.AnswerType, 'Choice'),
            r.ParentReference,
            r.Unit,
            r.Direction,
            r.PassValue,
            r.WarnValue,
            r.MinValue,
            r.MaxValue,
            r.EvidenceType,
            EvidenceName        =   cast(null as varchar(100)),     -- CFGC: no evidence types
            Impact              =   isnull(r.Impact, 'Medium'),
            r.RiskStatement,
            TargetText          =   case when r.AnswerType = 'Number' and r.PassValue is not null and not (r.PassValue = 0 and r.Direction = 'Higher')   -- CFGC: a fact with no target
                                         then concat(format(r.PassValue, '0.##'), ' ', r.Unit,
                                                     case r.Direction when 'Lower' then ' or fewer' else ' or more' end) end,
            a.AnswerNumber,
            a.AnswerResult,
            a.AnswerFileName,
            a.AnswerFilePath
from        CFG.Workbooks_Assignments           a
join        CFG.PlayBooks_Collection_Questions  q   on  q.PlayBooks_Collection_QuestionsID = a.PlayBooks_Collection_QuestionsID
join        CFG.Playbooks_Collection            c   on  c.Playbooks_CollectionID = q.Playbooks_CollectionID
left join   CFG.Playbooks_Library_Question_Rules r  on  r.Playbooks_LibraryID = c.Playbooks_LibraryID and r.Reference = a.pbqQReference
GO

---------------------------------------------------------------------------------------------- Workbooks_Answer_Value
---------------------------------------------------------------------------------------------- answering with a number or a document
CREATE OR ALTER PROCEDURE CFG.Workbooks_Answer_Value (
        @inCmd              varchar(20),                -- NUMBER | DOCUMENT | TEXT | DATE | CLEAR
        @inAssignmentID     varchar(20),
        @inNumber           decimal(18,2)  = null,      -- NUMBER
        @inDate             date           = null,      -- DATE (TEXT uses @inComment)
        @inFileName         varchar(260)   = null,      -- DOCUMENT: the uploaded file's name
        @inStoragePath      varchar(1000)  = null,      -- DOCUMENT: where the portal stored it
        @inDocumentStatus   varchar(20)    = 'Provided',-- DOCUMENT: Provided / In draft / Not available
        @inComment          varchar(4000)  = null,
        @inBy               varchar(60)    = 'System'
)
as
--[Purpose : answer a Number or Document question; the value is checked against the rule and recorded as one of the
--[          question's normal answers (via Workbooks_Answer_Manage), so scoring works as for any other question
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              11/11/26    Rab / Claude    CFGC: TEXT and DATE answers (recorded as "Answered", the text or date in the comment);
--[                                             a document is kept with the answer (no evidence analysis)
---- security check (CFG.Security_Permissions; portal connections only)
declare @SecError varchar(400) = CFG.Session_Check('Workbooks_Answer_Value', @inCmd, CFG.Session_OrgOf('Assignment', @inAssignmentID), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if CFG.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'CFG.UserID') as varchar(60)), @inBy)

set nocount on
set xact_abort on
declare @WB varchar(20), @Ref varchar(10), @Type varchar(20), @Unit varchar(20), @Dir varchar(10), @Pass decimal(18,2), @Warn decimal(18,2),
        @Min decimal(18,2), @Max decimal(18,2), @EvType varchar(50), @Target varchar(100), @QID nvarchar(20),
        @Result varchar(10), @Response varchar(400), @Comment varchar(4000), @Score decimal(5,2), @n varchar(40), @rc int

select  @WB = v.WorkbooksID, @Ref = v.Reference, @Type = v.AnswerType, @Unit = v.Unit, @Dir = v.Direction, @Pass = v.PassValue,
        @Warn = v.WarnValue, @Min = v.MinValue, @Max = v.MaxValue, @EvType = v.EvidenceType, @Target = v.TargetText,
        @QID = a.PlayBooks_Collection_QuestionsID
from    CFG.Workbooks_Question_Rules_View v
join    CFG.Workbooks_Assignments a on a.Workbooks_AssignmentsID = v.Workbooks_AssignmentsID
where   v.Workbooks_AssignmentsID = @inAssignmentID
if @WB is null BEGIN raiserror('Workbook question %s not found.', 16, 1, @inAssignmentID); return 1; END
if @inCmd not in ('NUMBER', 'DOCUMENT', 'TEXT', 'DATE', 'CLEAR') BEGIN raiserror('Unknown command %s - use NUMBER, DOCUMENT, TEXT, DATE or CLEAR.', 16, 1, @inCmd); return 1; END

if @inCmd = 'CLEAR' BEGIN
    BEGIN TRAN
        exec @rc = CFG.Workbooks_Answer_Manage 'CLEAR', @inAssignmentID = @inAssignmentID, @inWorkbookID = @WB, @inAnsweredBy = @inBy
        update CFG.Workbooks_Assignments set AnswerNumber = null, AnswerResult = null, AnswerFileName = null, AnswerFilePath = null
        where  Workbooks_AssignmentsID = @inAssignmentID
    COMMIT
    return 0
END

if @inCmd = 'NUMBER' BEGIN
    if @Type <> 'Number' BEGIN raiserror('Question %s is not answered with a number.', 16, 1, @Ref); return 1; END
    if @inNumber is null BEGIN raiserror('Enter a number.', 16, 1); return 1; END
    if (@Min is not null and @inNumber < @Min) or (@Max is not null and @inNumber > @Max) BEGIN
        declare @MinT varchar(20) = format(@Min, '0.##'), @MaxT varchar(20) = format(@Max, '0.##')
        raiserror('The answer must be between %s and %s.', 16, 1, @MinT, @MaxT); return 1;
    END
    set @Result = case when @Dir = 'Higher' then case when @inNumber >= @Pass then 'Pass' when @inNumber >= @Warn then 'Warn' else 'Fail' end
                       else                     case when @inNumber <= @Pass then 'Pass' when @inNumber <= @Warn then 'Warn' else 'Fail' end end
    set @n = format(@inNumber, '0.##')
    set @Comment = concat(@n, ' ', @Unit, case when nullif(@Target, '') is not null then concat(' (target: ', @Target, ')') end, case when nullif(trim(@inComment), '') is not null then concat('. ', trim(@inComment)) end)
END

if @inCmd = 'DOCUMENT' BEGIN
    if @Type <> 'Document' BEGIN raiserror('Question %s is not answered with a document.', 16, 1, @Ref); return 1; END
    if isnull(@inDocumentStatus, 'Provided') not in ('Provided', 'In draft', 'Not available') BEGIN
        raiserror('@inDocumentStatus must be Provided, In draft or Not available.', 16, 1); return 1;
    END
    if isnull(@inDocumentStatus, 'Provided') = 'Provided' and nullif(trim(@inFileName), '') is null
       and not exists (select 1 from CFG.Workbooks_Assignments where Workbooks_AssignmentsID = @inAssignmentID and AnswerFileName is not null) BEGIN
        raiserror('Upload the document first.', 16, 1); return 1;
    END
    set @Response = isnull(@inDocumentStatus, 'Provided')
    set @Comment = coalesce(nullif(trim(@inComment), ''),
                            case @Response when 'Provided' then concat('Document provided: ', coalesce(@inFileName, (select AnswerFileName from CFG.Workbooks_Assignments where Workbooks_AssignmentsID = @inAssignmentID)))
                                           when 'In draft' then 'Document is in draft.' else 'No document yet.' end)
END

if @inCmd = 'TEXT' BEGIN
    if @Type <> 'Text' BEGIN raiserror('Question %s is not answered with text.', 16, 1, @Ref); return 1; END
    if nullif(trim(@inComment), '') is null BEGIN raiserror('Enter an answer.', 16, 1); return 1; END
    select @Response = 'Answered', @Comment = trim(@inComment), @Result = 'Pass'
END

if @inCmd = 'DATE' BEGIN
    if @Type <> 'Date' BEGIN raiserror('Question %s is not answered with a date.', 16, 1, @Ref); return 1; END
    if @inDate is null BEGIN raiserror('Enter a date.', 16, 1); return 1; END
    select @Response = 'Answered', @Comment = format(@inDate, 'd MMM yyyy', 'en-GB'), @Result = 'Pass'
END

-- the answer the result maps to: best answer for a pass, worst for a fail, the one in between for "close"
if @inCmd = 'NUMBER'
    select top 1 @Response = pbqrResponse, @Score = pbqrScore
    from   CFG.PlayBooks_Collection_Questions_Responses
    where  PlayBooks_Collection_QuestionsID = @QID and pbqrScore is not null
    order  by case @Result when 'Pass' then -pbqrScore when 'Fail' then pbqrScore else abs(pbqrScore - 50) end, pbqrOrder
else
    select @Score = pbqrScore from CFG.PlayBooks_Collection_Questions_Responses
    where  PlayBooks_Collection_QuestionsID = @QID and pbqrResponse = @Response
if @Response is null BEGIN raiserror('Question %s has no answers to record this against.', 16, 1, @Ref); return 1; END
if @inCmd = 'DOCUMENT' set @Result = case when @Score >= 100 then 'Pass' when @Score > 0 then 'Warn' else 'Fail' end

BEGIN TRAN
    exec @rc = CFG.Workbooks_Answer_Manage 'ANSWER', @inAssignmentID = @inAssignmentID, @inWorkbookID = @WB,
                                           @inResponse = @Response, @inComment = @Comment, @inAnsweredBy = @inBy
    update  CFG.Workbooks_Assignments
    set     AnswerNumber   = case when @inCmd = 'NUMBER' then @inNumber else AnswerNumber end,
            AnswerResult   = @Result,
            AnswerFileName = case when @inCmd = 'DOCUMENT' and nullif(trim(@inFileName), '') is not null then @inFileName else AnswerFileName end,
            AnswerFilePath = case when @inCmd = 'DOCUMENT' and nullif(trim(@inFileName), '') is not null then @inStoragePath else AnswerFilePath end
    where   Workbooks_AssignmentsID = @inAssignmentID
COMMIT

select Reference = @Ref, Answer = @Response, Result = @Result, Score = @Score, Comment = @Comment
return 0
GO

---------------------------------------------------------------------------------------------- Library_Questions_View
CREATE OR ALTER VIEW CFG.Library_Questions_View
as
select      PublisherOrganisationsID = l.OrganisationsID,
            q.Playbooks_LibraryID,
            Playbook            =   l.pbName,
            Version             =   l.pbVersion,
            q.PlayBooks_Library_QuestionsID,
            Section             =   q.pbqSection,
            SubSection          =   q.pbqSubSection,
            QuestionOrder       =   q.pbqQOrder,
            Reference           =   q.pbqQNumber,
            Question            =   q.pbqQuestion,
            QuestionPlain       =   q.pbqQuestionPlain,
            Guidance            =   q.pbqQuestionDescription,
            DefaultGroup        =   q.pbqGroupName,
            Categories          =   (select string_agg(cat.pbqcCategoryName, ', ') from CFG.PlayBooks_Library_Questions_Categories cat
                                     where cat.PlayBooks_Library_QuestionsID = q.PlayBooks_Library_QuestionsID),
            Responsible         =   w.pbqwResponsible,
            Accountable         =   w.pbqwAccountable,
            Communicated        =   w.pbqwCommunicated,
            Informed            =   w.pbqwInformed,
            Answers             =   (select count(*) from CFG.PlayBooks_Library_Questions_Responses r
                                     where r.PlayBooks_Library_QuestionsID = q.PlayBooks_Library_QuestionsID)
from        CFG.PlayBooks_Library_Questions q
join        CFG.Playbooks_Library           l   on  l.Playbooks_LibraryID = q.Playbooks_LibraryID
outer apply (select top 1 * from CFG.PlayBooks_Library_Questions_Workflows x
             where x.PlayBooks_Library_QuestionsID = q.PlayBooks_Library_QuestionsID order by x.ID) w
GO

---------------------------------------------------------------------------------------------- Library_Question_Responses_View
CREATE OR ALTER VIEW CFG.Library_Question_Responses_View
as
select      PublisherOrganisationsID = l.OrganisationsID,
            q.Playbooks_LibraryID,
            r.PlayBooks_Library_QuestionsID,
            r.PlayBooks_Library_Questions_ResponsesID,
            AnswerOrder         =   r.pbqrOrder,
            Answer              =   r.pbqrResponse,
            Label               =   coalesce(nullif(k.kDescription, ''), r.pbqrResponse),
            Score               =   r.pbqrScore,
            RequiresDetail      =   cast(case when r.pbqrIsRequired = 'Yes' then 1 else 0 end as bit),
            r.pbqrKeywordsID,
            ResponseSet         =   replace(k.kCategoryName, 'ResponseSet_', '')
from        CFG.PlayBooks_Library_Questions_Responses r
join        CFG.PlayBooks_Library_Questions q   on  q.PlayBooks_Library_QuestionsID = r.PlayBooks_Library_QuestionsID
join        CFG.Playbooks_Library           l   on  l.Playbooks_LibraryID = q.Playbooks_LibraryID
left join   CFG.Keywords                    k   on  k.KeywordsID = r.pbqrKeywordsID
GO

---------------------------------------------------------------------------------------------- Collections_View
CREATE OR ALTER VIEW CFG.Collections_View
as
select      c.OrganisationsID,
            Organisation        =   o.oName,
            c.Playbooks_CollectionID,
            Title               =   coalesce(c.pbTitle, c.pbName),
            PlaybookName        =   c.pbName,
            Version             =   c.pbVersion,
            c.Playbooks_LibraryID,
            Description         =   c.pbDescription,
            Questions           =   ( select count(*) from CFG.PlayBooks_Collection_Questions q where q.Playbooks_CollectionID = c.Playbooks_CollectionID ),
            UnassignedQuestions =   ( select count(*) from CFG.PlayBooks_Collection_Questions q where q.Playbooks_CollectionID = c.Playbooks_CollectionID and q.GroupsID is null ),
            Workbooks           =   ( select count(*) from CFG.Workbooks w where w.PlayBooks_CollectionID = c.Playbooks_CollectionID ),
            c.Created,
            Retired             =   c.pbRetired,
            RetiredReason       =   c.pbRetiredReason,
            ReplacedBy          =   c.pbReplacedByID,
            ChargePerWorkbook   =   cast(0 as money),      -- CFGC: no library store
            NewVersionAvailable =   cast(0 as bit)
from        CFG.Playbooks_Collection    c
join        CFG.Organisations           o   on  o.OrganisationsID = c.OrganisationsID
GO

---------------------------------------------------------------------------------------------- Collection_Questions_View
---------------------------------------------------------------------------------------------- 4. question views
CREATE OR ALTER VIEW CFG.Collection_Questions_View
as
select      c.OrganisationsID,
            q.Playbooks_CollectionID,
            CollectionTitle     =   coalesce(c.pbTitle, c.pbName),
            q.PlayBooks_Collection_QuestionsID,
            Section             =   q.pbqSection,
            SubSection          =   q.pbqSubSection,
            QuestionOrder       =   q.pbqQOrder,
            Reference           =   q.pbqQNumber,
            Question            =   q.pbqQuestion,
            QuestionPlain       =   q.pbqQuestionPlain,
            Guidance            =   q.pbqQuestionDescription,
            q.GroupsID,
            GroupName           =   coalesce(g.gName, q.pbqGroupName),
            Categories          =   (select string_agg(cat.pbqcCategoryName, ', ') from CFG.PlayBooks_Collection_Questions_Categories cat
                                     where cat.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID),
            Responsible         =   w.pbqwResponsible,
            Accountable         =   w.pbqwAccountable,
            Communicated        =   w.pbqwCommunicated,
            Informed            =   w.pbqwInformed,
            Answers             =   (select count(*) from CFG.PlayBooks_Collection_Questions_Responses r
                                     where r.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID),
            InclusionBasis      =   q.pbqInclusionBasis,
            InclusionJustification = q.pbqInclusionJustification
from        CFG.PlayBooks_Collection_Questions  q
join        CFG.Playbooks_Collection            c   on  c.Playbooks_CollectionID = q.Playbooks_CollectionID
left join   CFG.Groups                          g   on  g.GroupsID = q.GroupsID
outer apply (select top 1 * from CFG.PlayBooks_Collection_Questions_Workflows x
             where x.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID order by x.ID) w
GO

---------------------------------------------------------------------------------------------- Collection_Question_Responses_View
CREATE OR ALTER VIEW CFG.Collection_Question_Responses_View
as
select      c.OrganisationsID,
            q.Playbooks_CollectionID,
            r.PlayBooks_Collection_QuestionsID,
            r.PlayBooks_Collection_Questions_ResponsesID,
            AnswerOrder         =   r.pbqrOrder,
            Answer              =   r.pbqrResponse,
            Label               =   coalesce(nullif(k.kDescription, ''), r.pbqrResponse),
            Score               =   r.pbqrScore,
            RequiresDetail      =   cast(case when r.pbqrIsRequired = 'Yes' then 1 else 0 end as bit),
            r.pbqrKeywordsID,
            ResponseSet         =   replace(k.kCategoryName, 'ResponseSet_', '')
from        CFG.PlayBooks_Collection_Questions_Responses r
join        CFG.PlayBooks_Collection_Questions  q   on  q.PlayBooks_Collection_QuestionsID = r.PlayBooks_Collection_QuestionsID
join        CFG.Playbooks_Collection            c   on  c.Playbooks_CollectionID = q.Playbooks_CollectionID
left join   CFG.Keywords                        k   on  k.KeywordsID = r.pbqrKeywordsID
GO

---------------------------------------------------------------------------------------------- Workbooks_View
CREATE OR ALTER VIEW CFG.Workbooks_View
as
select      w.OrganisationsID,
            Organisation        =   o.oName,
            w.WorkbooksID,
            w.WorkBookName,
            w.PlayBooks_CollectionID,
            CollectionTitle     =   c.pbTitle,
            w.Playbooks_LibraryID,
            StartDate           =   w.AssignedDate,
            w.DueDate,
            w.CompletionDate,
            w.TotalQuestions,
            w.CompletedQuestions,
            ProgressPct         =   cast(100.0 * isnull(w.CompletedQuestions, 0) / nullif(w.TotalQuestions, 0) as decimal(5,1)),
            WorkbookState       =   case when w.CompletionDate is not null then 'Complete'
                                         when w.AssignedDate > getdate() then 'Scheduled'
                                         when w.DueDate < getdate() then 'Overdue'
                                         else 'In progress' end,
            w.SectionFilter,
            w.CategoryFilter,
            w.ReferenceFilter,
            w.ExcludeFilter,
            w.ExclusionReason,
            PlaybookName        =   c.pbName,
            PlaybookVersion     =   c.pbVersion
from        CFG.Workbooks               w
join        CFG.Organisations           o   on  o.OrganisationsID = w.OrganisationsID
left join   CFG.Playbooks_Collection    c   on  c.Playbooks_CollectionID = w.PlayBooks_CollectionID
GO

---------------------------------------------------------------------------------------------- Workbooks_Answers_View
CREATE OR ALTER VIEW CFG.Workbooks_Answers_View
as
select      w.WorkbooksID,
            w.WorkBookName,
            Organisation        =   o.oName,
            w.DueDate,
            w.CompletionDate,
            a.Workbooks_AssignmentsID,
            QuestionOrder       =   a.pbqQNumber,
            Reference           =   a.pbqQReference,
            Section             =   a.pbqSection,
            Title               =   a.pbqSubSection,
            Question            =   a.pbqQuestion,
            QuestionPlain       =   a.pbqQuestionPlain,
            Guidance            =   a.pbqQuestionDescription,
            Answer              =   a.ChoiceAnswer,
            AnswerOrder         =   r.pbqrOrder,
            Score               =   r.pbqrScore,
            EvidenceRequired    =   r.pbqrIsRequired,
            a.AnswerComment,
            Evidence            =   a.Fileupload,
            a.AnsweredBy,
            a.AnsweredDate,
            IsAnswered          =   cast(case when a.PlayBooks_Collection_Questions_ResponsesID is null then 0 else 1 end as bit),
            a.PlayBooks_Collection_Questions_ResponsesID,
            AssignedGroup       =   g.gName,
            ResponsibleUsers    =   ( select string_agg(mv.MemberName, ', ') within group (order by mv.MemberName)
                                      from CFG.Groups_Members_View mv where mv.GroupsID = a.GroupsID and mv.RACI = 'R' ),
            AccountableUser     =   ( select top 1 mv.MemberName
                                      from CFG.Groups_Members_View mv where mv.GroupsID = a.GroupsID and mv.RACI = 'A' ),
            SuggestedResponsible=   wf.pbqwResponsible,
            SuggestedAccountable=   wf.pbqwAccountable
from        CFG.Workbooks                                   w
join        CFG.Workbooks_Assignments                       a   on  a.WorkbooksID = w.WorkbooksID
join        CFG.Organisations                               o   on  o.OrganisationsID = w.OrganisationsID
left join   CFG.Groups                                      g   on  g.GroupsID = a.GroupsID
left join   CFG.PlayBooks_Collection_Questions_Responses    r   on  r.PlayBooks_Collection_Questions_ResponsesID = a.PlayBooks_Collection_Questions_ResponsesID
left join   CFG.PlayBooks_Collection_Questions_Workflows    wf  on  wf.PlayBooks_Collection_QuestionsID = a.PlayBooks_Collection_QuestionsID
                                                                and wf.OrganisationsID = a.OrganisationsID
GO

---------------------------------------------------------------------------------------------- Workbooks_Choices_View
CREATE OR ALTER VIEW CFG.Workbooks_Choices_View
as
select      a.OrganisationsID,
            a.WorkbooksID,
            a.Workbooks_AssignmentsID,
            Reference       =   a.pbqQReference,
            QuestionOrder   =   a.pbqQNumber,
            r.PlayBooks_Collection_Questions_ResponsesID,
            Choice          =   r.pbqrResponse,
            Label           =   coalesce(nullif(k.kDescription, ''), r.pbqrResponse),
            SortOrder       =   r.pbqrOrder,
            Score           =   r.pbqrScore,
            RequiresDetail  =   cast(case when r.pbqrIsRequired = 'Yes' then 1 else 0 end as bit),
            r.pbqrKeywordsID,
            ResponseSet     =   replace(k.kCategoryName, 'ResponseSet_', ''),
            IsCurrentAnswer =   cast(case when a.PlayBooks_Collection_Questions_ResponsesID = r.PlayBooks_Collection_Questions_ResponsesID then 1 else 0 end as bit)
from        CFG.Workbooks_Assignments                       a
join        CFG.PlayBooks_Collection_Questions_Responses    r   on  r.PlayBooks_Collection_QuestionsID = a.PlayBooks_Collection_QuestionsID
left join   CFG.Keywords                                    k   on  k.KeywordsID = r.pbqrKeywordsID
GO

---------------------------------------------------------------------------------------------- Workbooks_Section_Score_View
CREATE OR ALTER VIEW CFG.Workbooks_Section_Score_View
as
with answers as (
    select      a.WorkbooksID,
                a.pbqSection,
                a.pbqQNumber,
                IsAnswered  =   case when a.PlayBooks_Collection_Questions_ResponsesID is null then 0 else 1 end,
                IsScored    =   case when r.pbqrScore is not null then 1 else 0 end,
                r.pbqrScore
    from        CFG.Workbooks_Assignments                       a
    left join   CFG.PlayBooks_Collection_Questions_Responses    r   on  r.PlayBooks_Collection_Questions_ResponsesID = a.PlayBooks_Collection_Questions_ResponsesID
)
select      w.WorkbooksID,
            w.WorkBookName,
            Organisation    =   o.oName,
            Section         =   case when grouping(x.pbqSection) = 1 then '(Overall)' else x.pbqSection end,
            SectionCode     =   case when grouping(x.pbqSection) = 1 then '(Overall)'
                                     else left(x.pbqSection, charindex(' ', x.pbqSection + ' ') - 1) end,
            SectionOrder    =   case when grouping(x.pbqSection) = 1 then 2147483647 else min(x.pbqQNumber) end,
            Questions       =   count(*),
            Answered        =   sum(x.IsAnswered),
            NotApplicable   =   sum(x.IsAnswered - x.IsScored),
            Scored          =   sum(x.IsScored),
            ScorePct        =   cast(sum(isnull(x.pbqrScore, 0)) / nullif(sum(x.IsScored), 0) as decimal(5,1)),
            AnsweredPct     =   cast(100.0 * sum(x.IsAnswered) / count(*) as decimal(5,1))
from        answers                 x
join        CFG.Workbooks           w   on  w.WorkbooksID = x.WorkbooksID
join        CFG.Organisations       o   on  o.OrganisationsID = w.OrganisationsID
group by    grouping sets ( (w.WorkbooksID, w.WorkBookName, o.oName, x.pbqSection),
                            (w.WorkbooksID, w.WorkBookName, o.oName) )
GO

---------------------------------------------------------------------------------------------- Workbooks_User_Tasks_View
CREATE OR ALTER VIEW CFG.Workbooks_User_Tasks_View
as
select      m.UsersID,
            m.MemberName,
            m.JobTitle,
            m.uEmailAddress,
            m.RACI,
            m.RACIRole,
            m.GroupName,
            w.WorkbooksID,
            w.WorkBookName,
            Organisation        =   m.Organisation,
            w.DueDate,
            a.Workbooks_AssignmentsID,
            QuestionOrder       =   a.pbqQNumber,
            Reference           =   a.pbqQReference,
            Section             =   a.pbqSection,
            Title               =   a.pbqSubSection,
            QuestionPlain       =   a.pbqQuestionPlain,
            Answer              =   a.ChoiceAnswer,
            IsAnswered          =   cast(case when a.PlayBooks_Collection_Questions_ResponsesID is null then 0 else 1 end as bit)
from        CFG.Workbooks_Assignments   a
join        CFG.Workbooks               w   on  w.WorkbooksID = a.WorkbooksID
join        CFG.Groups_Members_View     m   on  m.GroupsID = a.GroupsID
where       m.UserStatus = 'Active'
GO

---------------------------------------------------------------------------------------------- Portal_Library_Questions
CREATE OR ALTER VIEW CFG.Portal_Library_Questions          as select * from CFG.Library_Questions_View          where CFG.Library_CanSeeContent(Playbooks_LibraryID) = 1
GO

---------------------------------------------------------------------------------------------- Portal_Library_Question_Responses
CREATE OR ALTER VIEW CFG.Portal_Library_Question_Responses as select * from CFG.Library_Question_Responses_View where CFG.Library_CanSeeContent(Playbooks_LibraryID) = 1
GO

---------------------------------------------------------------------------------------------- Portal_Collections
CREATE OR ALTER VIEW CFG.Portal_Collections       as select * from CFG.Collections_View       where OrganisationsID = CAST(SESSION_CONTEXT(N'CFG.OrgID') AS nvarchar(20))
GO

---------------------------------------------------------------------------------------------- Portal_Collection_Questions
CREATE OR ALTER VIEW CFG.Portal_Collection_Questions          as select * from CFG.Collection_Questions_View          where OrganisationsID = CAST(SESSION_CONTEXT(N'CFG.OrgID') AS nvarchar(20))
GO

---------------------------------------------------------------------------------------------- Portal_Collection_Question_Responses
CREATE OR ALTER VIEW CFG.Portal_Collection_Question_Responses as select * from CFG.Collection_Question_Responses_View where OrganisationsID = CAST(SESSION_CONTEXT(N'CFG.OrgID') AS nvarchar(20))
GO

---------------------------------------------------------------------------------------------- Portal_Workbooks
CREATE OR ALTER VIEW CFG.Portal_Workbooks         as select * from CFG.Workbooks_View         where OrganisationsID = CAST(SESSION_CONTEXT(N'CFG.OrgID') AS nvarchar(20))
GO

---------------------------------------------------------------------------------------------- Portal_Workbooks_Answers
CREATE OR ALTER VIEW CFG.[Portal_Workbooks_Answers] AS SELECT * FROM CFG.[Workbooks_Answers_View] WHERE Organisation = CAST(SESSION_CONTEXT(N'CFG.OrgName') AS varchar(80));
GO

---------------------------------------------------------------------------------------------- Portal_Workbooks_Choices
CREATE OR ALTER VIEW CFG.Portal_Workbooks_Choices as select * from CFG.Workbooks_Choices_View where OrganisationsID = CAST(SESSION_CONTEXT(N'CFG.OrgID') AS nvarchar(20))
GO

---------------------------------------------------------------------------------------------- Portal_Workbooks_Rules
CREATE OR ALTER VIEW CFG.Portal_Workbooks_Rules as select * from CFG.Workbooks_Question_Rules_View where OrganisationsID = CAST(SESSION_CONTEXT(N'CFG.OrgID') AS nvarchar(20))
GO

---------------------------------------------------------------------------------------------- Portal_Workbooks_Section_Score
CREATE OR ALTER VIEW CFG.[Portal_Workbooks_Section_Score] AS SELECT * FROM CFG.[Workbooks_Section_Score_View] WHERE Organisation = CAST(SESSION_CONTEXT(N'CFG.OrgName') AS varchar(80));
GO

---------------------------------------------------------------------------------------------- Portal_Workbooks_User_Tasks
CREATE OR ALTER VIEW CFG.[Portal_Workbooks_User_Tasks] AS SELECT * FROM CFG.[Workbooks_User_Tasks_View] WHERE Organisation = CAST(SESSION_CONTEXT(N'CFG.OrgName') AS varchar(80));
GO

---------------------------------------------------------------------------------------------- Portal_My_Tasks
-- the active user's own tasks (as a persona: that person's tasks)
CREATE OR ALTER VIEW CFG.Portal_My_Tasks as
select * from CFG.Workbooks_User_Tasks_View
where  UsersID = CAST(SESSION_CONTEXT(N'CFG.UsersID') AS nvarchar(20))
and    Organisation = CAST(SESSION_CONTEXT(N'CFG.OrgName') AS varchar(80))
GO

---------------------------------------------------------------------------------------------- Portal_Playbooks_Library_Catalog
CREATE OR ALTER VIEW CFG.[Portal_Playbooks_Library_Catalog] AS SELECT * FROM CFG.[Playbooks_Library_Catalog] WHERE SESSION_CONTEXT(N'CFG.OrgID') IS NOT NULL;
GO

---------------------------------------------------------------------------------------------- Playbooks_Library_Tr_LibraryList_Refresh
CREATE OR ALTER trigger	CFG.Playbooks_Library_Tr_LibraryList_Refresh
on				CFG.Playbooks_Library
After			INSERT, UPDATE
as

exec CFG.Playbooks_Library_Catalog_Manage	'REFRESH'
---select * from CFG.Playbooks_Library_Catalog
GO

---------------------------------------------------------------------------------------------- Playbooks_Library_Questions_Tr_LibraryList_Refresh
CREATE OR ALTER trigger	CFG.Playbooks_Library_Questions_Tr_LibraryList_Refresh
on				CFG.Playbooks_Library_Questions
After			INSERT, UPDATE
as

exec CFG.Playbooks_Library_Catalog_Manage	'REFRESH'
---select * from CFG.Playbooks_Library_Catalog
GO

---------------------------------------------------------------------------------------------- Playbooks_Library_Questions_Categories_Tr_LibraryList_Refresh
CREATE OR ALTER trigger	CFG.Playbooks_Library_Questions_Categories_Tr_LibraryList_Refresh
on				CFG.Playbooks_Library_Questions_Categories
After			INSERT, UPDATE
as

exec CFG.Playbooks_Library_Catalog_Manage	'REFRESH'
---select * from CFG.Playbooks_Library_Catalog
GO

---------------------------------------------------------------------------------------------- Playbooks_Library_Questions_Responses_Tr_LibraryList_Refresh
CREATE OR ALTER trigger	CFG.Playbooks_Library_Questions_Responses_Tr_LibraryList_Refresh
on				CFG.Playbooks_Library_Questions_Responses
After			INSERT, UPDATE
as

exec CFG.Playbooks_Library_Catalog_Manage	'REFRESH'
---select * from CFG.Playbooks_Library_Catalog
GO

---------------------------------------------------------------------------------------------- Playbooks_Library_Questions_Workflows_Tr_LibraryList_Refresh
CREATE OR ALTER trigger	CFG.Playbooks_Library_Questions_Workflows_Tr_LibraryList_Refresh
on				CFG.Playbooks_Library_Questions_Workflows
After			INSERT, UPDATE
as

exec CFG.Playbooks_Library_Catalog_Manage	'REFRESH'
---select * from CFG.Playbooks_Library_Catalog
GO

---------------------------------------------------------------------------------------------- Session_OrgOf
---------------------------------------------------------------------------------------------- Session_OrgOf v1.1
CREATE OR ALTER FUNCTION CFG.Session_OrgOf (@inKind varchar(20), @inValue varchar(100))
RETURNS nvarchar(20)
AS
--[Purpose : the organisation an object belongs to (Org = code / ID / '/Name', Collection, Workbook, Assignment, Login,
--[          Library = the publisher, Purchase / Execution / Notification = the buying organisation)
--[Version 1.1  01/11/26  Rab / Claude  Library, Purchase, Execution, Notification
BEGIN
    IF @inValue IS NULL RETURN NULL;
    RETURN CASE @inKind
        WHEN 'Org'          THEN CFG.GETOrganisationID('GETID', @inValue)
        WHEN 'Collection'   THEN (SELECT OrganisationsID FROM CFG.Playbooks_Collection   WHERE Playbooks_CollectionID  = @inValue)
        WHEN 'Workbook'     THEN (SELECT OrganisationsID FROM CFG.Workbooks              WHERE WorkbooksID             = @inValue)
        WHEN 'Assignment'   THEN (SELECT OrganisationsID FROM CFG.Workbooks_Assignments  WHERE Workbooks_AssignmentsID = @inValue)
        WHEN 'Login'        THEN (SELECT OrganisationsID FROM CFG.Logins                 WHERE LoginsID                = @inValue)
        WHEN 'Library'      THEN (SELECT OrganisationsID FROM CFG.Playbooks_Library      WHERE Playbooks_LibraryID     = @inValue)
    END;
END
GO

---------------------------------------------------------------------------------------------- Notes_Save
CREATE OR ALTER PROCEDURE CFG.Notes_Save (
        @inRecord       varchar(30),        -- Organisation | User | Group | Collection | Workbook | Library
        @inID           nvarchar(20),       -- the record's ID (e.g. UsersID)
        @inNotes        varchar(2000),      -- the note as it is now; '' clears the Notes field (the journal is kept)
        @inBy           varchar(60) = 'System'
)
as
--[Purpose : save a record's note and, when it has changed, add it to the top of the record's notes journal
--[ChangeLog
--[1.0              02/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Table sysname, @Key sysname, @NotesCol sysname, @HistCol sysname, @Org nvarchar(20), @Old varchar(2000),
        @Found bit = 0, @sql nvarchar(max), @Now datetime = getdate(), @Who nvarchar(200)

select  @Table = t.TableName, @Key = t.KeyName, @NotesCol = t.NotesCol, @HistCol = t.HistCol
from    (values ('Organisation', 'Organisations',        'OrganisationsID',        'oNotes', 'oNotes_History'),
                ('User',         'Users',                'UsersID',                'Notes',  'Notes_History'),
                ('Group',        'Groups',               'GroupsID',               'Notes',  'Notes_History'),
                ('Collection',   'Playbooks_Collection', 'Playbooks_CollectionID', 'Notes',  'Notes_History'),
                ('Workbook',     'Workbooks',            'WorkbooksID',            'Notes',  'Notes_History'),
                ('Library',      'Playbooks_Library',    'Playbooks_LibraryID',    'Notes',  'Notes_History')
        ) t (RecordType, TableName, KeyName, NotesCol, HistCol)
where   t.RecordType = @inRecord
if @Table is null BEGIN raiserror('Notes cannot be kept on %s records.', 16, 1, @inRecord); return 1; END

set @sql = N'select @Org = OrganisationsID, @Old = ' + quotename(@NotesCol) + N', @Found = 1 from CFG.' + quotename(@Table)
         + N' where ' + quotename(@Key) + N' = @ID'
exec sp_executesql @sql, N'@ID nvarchar(20), @Org nvarchar(20) output, @Old varchar(2000) output, @Found bit output',
                   @inID, @Org output, @Old output, @Found output
if @Found = 0 BEGIN raiserror('That %s was not found.', 16, 1, @inRecord); return 1; END

---- security check (CFG.Security_Permissions; portal connections only)
declare @SecError varchar(400) = CFG.Session_Check('Notes_Save', @inRecord, @Org, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if CFG.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'CFG.UserID') as varchar(60)), @inBy)

set @inNotes = nullif(trim(replace(@inNotes, char(13) + char(10), char(10))), '')
if isnull(@inNotes, '') = isnull(trim(replace(@Old, char(13) + char(10), char(10))), '') BEGIN
    select Notes = @Old, Saved = cast(0 as bit)     -- nothing changed: no journal entry
    return 0
END

-- who: the person's name and user ID when it comes from the portal, otherwise whoever ran it
select  @Who = u.uFullName + ' (' + u.uLoginAccount + ')'
from    CFG.Users u
where   u.UsersID = cast(SESSION_CONTEXT(N'CFG.UsersID') as nvarchar(20)) and CFG.Session_IsPortal() = 1
set @Who = coalesce(@Who, @inBy)
declare @Header nvarchar(300) = format(@Now, 'dd MMM yyyy HH:mm', 'en-GB') + N' ' + nchar(183) + N' ' + @Who

-- a cleared note changes the Notes field only; a new or changed note goes to the top of the journal
set @sql = N'update CFG.' + quotename(@Table) + N'
    set  ' + quotename(@NotesCol) + N' = @Notes,
         ' + quotename(@HistCol) + N' = case when @Notes is null then ' + quotename(@HistCol) + N'
                  else concat(@Header, char(10), @Notes, char(10), replicate(''-'', 40), char(10), ' + quotename(@HistCol) + N') end,
         Modified = @Now, ModifiedBy = left(@By, 20)
    where ' + quotename(@Key) + N' = @ID'
exec sp_executesql @sql, N'@ID nvarchar(20), @Notes varchar(2000), @Header nvarchar(300), @Now datetime, @By varchar(60)',
                   @inID, @inNotes, @Header, @Now, @inBy
select Notes = @inNotes, Saved = cast(1 as bit)
return 0
GO

---------------------------------------------------------------------------------------------- Portal_Record_Notes
-- the session organisation's record notes (the journal is newest first)
CREATE OR ALTER VIEW CFG.Portal_Record_Notes
as
select  n.* from (
select  RecordType = 'Organisation', RecordID = OrganisationsID, OrganisationsID, Notes = oNotes, Notes_History = oNotes_History from CFG.Organisations
union all select 'User',       UsersID,                OrganisationsID, Notes, Notes_History from CFG.Users
union all select 'Group',      GroupsID,               OrganisationsID, Notes, Notes_History from CFG.Groups
union all select 'Collection', Playbooks_CollectionID, OrganisationsID, Notes, Notes_History from CFG.Playbooks_Collection
union all select 'Workbook',   WorkbooksID,            OrganisationsID, Notes, Notes_History from CFG.Workbooks
union all select 'Library',    Playbooks_LibraryID,    OrganisationsID, Notes, Notes_History from CFG.Playbooks_Library
) n
where   n.OrganisationsID = cast(SESSION_CONTEXT(N'CFG.OrgID') as nvarchar(20))
GO

---------------------------------------------------------------------------------------------- Choices_View
---------------------------------------------------------------------------------------------- base views
CREATE OR ALTER VIEW CFG.Choices_View
as
select      k.KeywordsID,
            k.OrganisationsID,
            Category        =   k.kCategoryName,
            Value           =   k.kName,
            Label           =   coalesce(nullif(k.kDescription, ''), k.kName),
            SortOrder       =   k.kOrder,
            Score           =   k.kSelectedValue,
            RequiresDetail  =   k.kRequiresDetail,
            AppliesTo       =   k.kFieldName,
            Status          =   ks.kName
from        CFG.Keywords k
left join   CFG.Keywords ks on ks.KeywordsID = k.StatusID
where       k.kCategoryName like 'ResponseSet[_]%'
or          k.kCategoryName in ('RACI', 'PartnerAccessLevel', 'EvidenceKind', 'UserRole', 'OrgType', 'InclusionBasis', 'DefaultGroup', 'RecordState')
or          k.kCategoryName like 'DHS[_]Map[_]%'                -- 20/11/26: the data import options (29)
GO
