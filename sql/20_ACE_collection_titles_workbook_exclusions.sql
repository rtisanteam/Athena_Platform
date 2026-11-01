/*  AthenaCE - collection titles, workbook exclusions and scheduled workbooks.

    Schema (appended to base + Transactions_ tables in the same order):
      Playbooks_Collection.pbTitle      varchar(100)   the organisation's own title for its collection, e.g.
                                                       "OurClient ISMS - ISO 27001 for charity therapy services";
                                                       pbName stays the playbook name. Existing collections take pbName.
      Workbooks.ExcludeFilter           varchar(4000)  question references left out of the workbook
      Workbooks.ExclusionReason         varchar(4000)  why (e.g. for the Statement of Applicability)

    Playbooks_Library_Catalog_Manage v1.8
      'CopyL2C'   ..., @inTitle = '...'                         title for the new collection (default: its name)
      'SETTITLE'  <Playbooks_CollectionID>, @inTitle = '...'    change a collection's title
      'CopyC2W'   ..., @inExcludeReferences = 'A.8.4, A.8.25', @inExclusionReason = '...',
                       @inStartDate = '2027-01-01', @inDueDate = '2027-03-31'
                  exclusions are applied after any section / category / reference filters and need a reason;
                  @inStartDate sets AssignedDate for a scheduled workbook (default: now)
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF COL_LENGTH('ACE.Playbooks_Collection', 'pbTitle') IS NULL
    ALTER TABLE ACE.Playbooks_Collection ADD pbTitle varchar(100) NULL;
IF COL_LENGTH('ACE.Transactions_Playbooks_Collection', 'pbTitle') IS NULL
    ALTER TABLE ACE.Transactions_Playbooks_Collection ADD pbTitle varchar(100) NULL;
IF COL_LENGTH('ACE.Workbooks', 'ExcludeFilter') IS NULL
    ALTER TABLE ACE.Workbooks ADD ExcludeFilter varchar(4000) NULL, ExclusionReason varchar(4000) NULL;
IF COL_LENGTH('ACE.Transactions_Workbooks', 'ExcludeFilter') IS NULL
    ALTER TABLE ACE.Transactions_Workbooks ADD ExcludeFilter varchar(4000) NULL, ExclusionReason varchar(4000) NULL;
GO

UPDATE ACE.Playbooks_Collection SET pbTitle = pbName WHERE pbTitle IS NULL;
GO
CREATE OR ALTER PROCEDURE ACE.Playbooks_Library_Catalog_Manage (
        @inCmd      varchar(20),
        @inParm1        varchar(20)   = null,   -- REFRESH: n/a | CopyL2C: Playbooks_LibraryID | CopyC2W, List*: Playbooks_CollectionID
        @inParm2        varchar(100)  = null,   -- CopyL2C: target organisation (OrganisationsID or '/Name') | CopyC2W: workbook name
        @inParm3        varchar(60)   = null,   -- CopyL2C: collection name (defaults to the library pbName)
        @inDueDate      datetime      = null,   -- CopyC2W: workbook due date
        @inSections     varchar(1000) = null,   -- CopyC2W: comma-separated section codes / names      (null = no section filter)
        @inCategories   varchar(1000) = null,   -- CopyC2W: comma-separated category names            (null = no category filter)
        @inReferences   varchar(4000) = null,   -- CopyC2W: comma-separated question references       (null = no reference filter)
        @inTitle        varchar(100)  = null,   -- CopyL2C / SETTITLE: collection title (CopyL2C default = collection name)
        @inExcludeReferences varchar(4000) = null,  -- CopyC2W: question references to leave out of the workbook
        @inExclusionReason   varchar(4000) = null,  -- CopyC2W: why they are left out (required with exclusions)
        @inStartDate    datetime      = null    -- CopyC2W: when the workbook starts (AssignedDate; default now)
)
as

/*----------  testing code
    select * from ACE.Playbooks_Library_Catalog
    select * from ACE.Playbooks_Collection
    select * from ACE.Workbooks

    exec ACE.Playbooks_Library_Catalog_Manage   'REFRESH'

    exec ACE.Playbooks_Library_Catalog_Manage   'CopyL2C',  'TZJ4U541826002', '/ACEDemo'

    exec ACE.Playbooks_Library_Catalog_Manage   'CopyC2W',  'TZJ4U595082421', 'ISO 27001 Readiness 2026', @inDueDate = '2026-12-31'

    exec ACE.Playbooks_Library_Catalog_Manage   'ListSections', 'TZJ4U595082421'

    exec ACE.Playbooks_Library_Catalog_Manage   'CopyC2W',  'TZJ4U595082421', 'People and physical review', @inSections = 'A.6, A.7'

    exec ACE.Playbooks_Library_Catalog_Manage   'ListCategories', 'TZJ4U595082421'

    exec ACE.Playbooks_Library_Catalog_Manage   'CopyC2W',  'TZJ4U595082421', 'Access controls', @inReferences = 'A.5.15, A.5.16, A.5.17, A.5.18, A.8.2, A.8.5'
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

    delete ACE.Playbooks_Library_Catalog

    insert into ACE.Playbooks_Library_Catalog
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
            'pbQuestionsTotal'      =   (select count(*)  from ACE.Playbooks_Library_Questions pbq where pb.Playbooks_LibraryID =   pbq.Playbooks_LibraryID),
            'pbResponsesTotal'      =   cast( 0 as int),
            'pbCategoriesTotal'     =   cast( 0 as int),
            'pbWorkflowsTotal'      =   cast( 0 as int)

    from    ACE.Playbooks_Library pb

END ------Refresh the Library Catalog


---------------------------------------------------------------------------------------------------------------------- CopyL2C
if  @Cmd    =   'CopyL2C'  BEGIN  ----Library to Collection

    set xact_abort on

    if @LibraryItemID is null or @inParm2 is null BEGIN
        raiserror('CopyL2C needs a Playbooks_LibraryID and a target organisation (OrganisationsID or /Name).', 16, 1)
        return 1
    END

    select  @TargetOrgID    =   ACE.GETOrganisationID('GETID', @inParm2)
    if @TargetOrgID is null BEGIN
        raiserror('Target organisation %s not found.', 16, 1, @inParm2)
        return 1
    END

    select  @CollectionName     =   coalesce(@inParm3, pbName),
            @CollectionVersion  =   pbVersion
    from    ACE.Playbooks_Library
    where   Playbooks_LibraryID =   @LibraryItemID

    if @CollectionVersion is null BEGIN
        raiserror('Library playbook %s not found.', 16, 1, @LibraryItemID)
        return 1
    END

    if exists ( select 1 from ACE.Playbooks_Collection
                where OrganisationsID = @TargetOrgID and pbName = @CollectionName and pbVersion = @CollectionVersion ) BEGIN
        raiserror('Organisation %s already has a collection named "%s" version %s.', 16, 1, @inParm2, @CollectionName, @CollectionVersion)
        return 1
    END

    BEGIN TRAN

        ------------------------------------------------------------------------default groups for the organisation (if missing)
        insert into ACE.Groups (StatusID, OrganisationsID, gName, gDescription, Created, CreatedBy)
        select      k.StatusID, @TargetOrgID, k.kName, k.kDescription, @Now, 'System'
        from        ACE.Keywords k
        where       k.OrganisationsID   =   ACE.GETOrganisationID('GETID', '/System')
        and         k.kCategoryName     =   'DefaultGroup'
        and         not exists (select 1 from ACE.Groups g where g.OrganisationsID = @TargetOrgID and g.gName = k.kName)
        order by    k.kOrder

        ------------------------------------------------------------------------Playbooks_Collection (ID set by trigger)
        insert into ACE.Playbooks_Collection
                    (   StatusID,       OrganisationsID,    pbName,             pbVersion,      pbDescription,
                        Playbooks_LibraryID,                pbTitle,            Created,        CreatedBy )
        select          StatusID,       @TargetOrgID,       @CollectionName,    pbVersion,      pbDescription,
                        Playbooks_LibraryID,                coalesce(nullif(trim(@inTitle), ''), @CollectionName),
                                                                                @Now,           'System'
        from        ACE.Playbooks_Library
        where       Playbooks_LibraryID     =   @LibraryItemID

        select      @Item_CollectionID      =   Playbooks_CollectionID
        from        ACE.Playbooks_Collection
        where       OrganisationsID =   @TargetOrgID
        and         pbName          =   @CollectionName
        and         pbVersion       =   @CollectionVersion

        ------------------------------------------------------------------------PlayBooks_Collection_Questions
        insert into ACE.PlayBooks_Collection_Questions
                    (   StatusID,       Playbooks_CollectionID,     pbqSection,     pbqSubSection,      pbqQOrder,
                        pbqQNumber,     pbqQuestion,                pbqQuestionDescription,             pbqQuestionPlain,
                        pbqGroupName,   GroupsID,
                        Created,        CreatedBy )
        select          lq.StatusID,    @Item_CollectionID,         lq.pbqSection,  lq.pbqSubSection,   lq.pbqQOrder,
                        lq.pbqQNumber,  lq.pbqQuestion,             lq.pbqQuestionDescription,          lq.pbqQuestionPlain,
                        lq.pbqGroupName,
                        ( select g.GroupsID from ACE.Groups g where g.OrganisationsID = @TargetOrgID and g.gName = lq.pbqGroupName ),
                        @Now,           'System'
        from        ACE.PlayBooks_Library_Questions lq
        where       lq.Playbooks_LibraryID  =   @LibraryItemID
        order by    pbqQOrder

        ------------------------------------------------------------------------map library question -> collection question
        declare @Map table ( LibraryQuestionID varchar(20) primary key, CollectionQuestionID varchar(20) not null )

        insert into @Map
        select      lq.PlayBooks_Library_QuestionsID, cq.PlayBooks_Collection_QuestionsID
        from        ACE.PlayBooks_Library_Questions     lq
        join        ACE.PlayBooks_Collection_Questions  cq
                on  cq.Playbooks_CollectionID   =   @Item_CollectionID
                and cq.pbqSection               =   lq.pbqSection
                and cq.pbqQOrder                =   lq.pbqQOrder
                and cq.pbqQNumber               =   lq.pbqQNumber
                and cq.pbqQuestion              =   lq.pbqQuestion
        where       lq.Playbooks_LibraryID      =   @LibraryItemID

        if (select count(*) from @Map) <> (select count(*) from ACE.PlayBooks_Library_Questions where Playbooks_LibraryID = @LibraryItemID) BEGIN
            rollback
            raiserror('Could not map every library question to its collection copy - nothing copied.', 16, 1)
            return 1
        END

        ------------------------------------------------------------------------PlayBooks_Collection_Questions_Responses
        insert into ACE.PlayBooks_Collection_Questions_Responses
                    (   StatusID,       PlayBooks_Collection_QuestionsID,   pbqrOrder,      pbqrResponse,
                        pbqrIsRequired, pbqrScore,      Created,            CreatedBy )
        select          r.StatusID,     m.CollectionQuestionID,             r.pbqrOrder,    r.pbqrResponse,
                        r.pbqrIsRequired, r.pbqrScore,  @Now,               'System'
        from        ACE.PlayBooks_Library_Questions_Responses r
        join        @Map m  on  m.LibraryQuestionID = r.PlayBooks_Library_QuestionsID

        ------------------------------------------------------------------------PlayBooks_Collection_Questions_Categories
        insert into ACE.PlayBooks_Collection_Questions_Categories
                    (   StatusID,       OrganisationsID,    PlayBooks_Collection_QuestionsID,   pbqcCategoryName,
                        Created,        CreatedBy )
        select          c.StatusID,     @TargetOrgID,       m.CollectionQuestionID,             c.pbqcCategoryName,
                        @Now,           'System'
        from        ACE.PlayBooks_Library_Questions_Categories c
        join        @Map m  on  m.LibraryQuestionID = c.PlayBooks_Library_QuestionsID

        ------------------------------------------------------------------------PlayBooks_Collection_Questions_Workflows
        insert into ACE.PlayBooks_Collection_Questions_Workflows
                    (   StatusID,       OrganisationsID,    PlayBooks_Collection_QuestionsID,   pbqwResponsible,
                        pbqwAccountable, pbqwCommunicated,  pbqwInformed,
                        Created,        CreatedBy )
        select          w.StatusID,     @TargetOrgID,       m.CollectionQuestionID,             w.pbqwResponsible,
                        w.pbqwAccountable, w.pbqwCommunicated, w.pbqwInformed,
                        @Now,           'System'
        from        ACE.PlayBooks_Library_Questions_Workflows w
        join        @Map m  on  m.LibraryQuestionID = w.PlayBooks_Library_QuestionsID

    COMMIT

    select  Playbooks_CollectionID  =   @Item_CollectionID,
            OrganisationsID         =   @TargetOrgID,
            pbName                  =   @CollectionName,
            pbVersion               =   @CollectionVersion,
            Questions               =   (select count(*) from @Map),
            Responses               =   (select count(*) from ACE.PlayBooks_Collection_Questions_Responses  x join @Map m on m.CollectionQuestionID = x.PlayBooks_Collection_QuestionsID),
            Categories              =   (select count(*) from ACE.PlayBooks_Collection_Questions_Categories x join @Map m on m.CollectionQuestionID = x.PlayBooks_Collection_QuestionsID),
            Workflows               =   (select count(*) from ACE.PlayBooks_Collection_Questions_Workflows  x join @Map m on m.CollectionQuestionID = x.PlayBooks_Collection_QuestionsID)

END ----Library to Collection

---------------------------------------------------------------------------------------------------------------------- ListSections
if  @Cmd    =   'ListSections'  BEGIN  ----Sections available for tailoring a workbook

    select      SectionCode     =   left(pbqSection, charindex(' ', pbqSection + ' ') - 1),
                pbqSection,
                Questions       =   count(*)
    from        ACE.PlayBooks_Collection_Questions
    where       Playbooks_CollectionID  =   @inParm1
    group by    pbqSection
    order by    min(pbqQOrder)

END ----Sections

---------------------------------------------------------------------------------------------------------------------- SETTITLE
if  @Cmd    =   'SETTITLE'  BEGIN  ----Collection title
    if not exists (select 1 from ACE.Playbooks_Collection where Playbooks_CollectionID = @inParm1) BEGIN
        raiserror('Collection %s not found.', 16, 1, @inParm1); return 1;
    END
    if isnull(trim(@inTitle), '') = '' BEGIN raiserror('@inTitle is required.', 16, 1); return 1; END
    update  ACE.Playbooks_Collection
    set     pbTitle = trim(@inTitle), Modified = @Now, ModifiedBy = 'System'
    where   Playbooks_CollectionID = @inParm1
    select  Playbooks_CollectionID, pbTitle, pbName, pbVersion from ACE.Playbooks_Collection where Playbooks_CollectionID = @inParm1
END ----Collection title
---------------------------------------------------------------------------------------------------------------------- ListCategories
if  @Cmd    =   'ListCategories'  BEGIN  ----Categories available for tailoring a workbook

    select      c.pbqcCategoryName,
                Questions       =   count(*)
    from        ACE.PlayBooks_Collection_Questions              q
    join        ACE.PlayBooks_Collection_Questions_Categories   c   on  c.PlayBooks_Collection_QuestionsID = q.PlayBooks_Collection_QuestionsID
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
    from    ACE.Playbooks_Collection
    where   Playbooks_CollectionID  =   @Item_CollectionID

    if @TargetOrgID is null BEGIN
        raiserror('Collection %s not found.', 16, 1, @Item_CollectionID)
        return 1
    END

    if len(@WorkbookName) > 60 BEGIN
        raiserror('Workbook name must be 60 characters or fewer.', 16, 1)
        return 1
    END

    if exists ( select 1 from ACE.Workbooks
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
    from    ACE.PlayBooks_Collection_Questions
    where   Playbooks_CollectionID  =   @Item_CollectionID

    insert into @QCat
    select  c.PlayBooks_Collection_QuestionsID, c.pbqcCategoryName
    from    ACE.PlayBooks_Collection_Questions_Categories c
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
        delete  s
        from    @Selected s join @Q q on q.QuestionID = s.QuestionID join @Excluded e on e.Token = q.Reference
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
        insert into ACE.Workbooks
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
        from        ACE.Playbooks_Collection
        where       Playbooks_CollectionID  =   @Item_CollectionID

        select      @Item_WorkbookID        =   WorkbooksID
        from        ACE.Workbooks
        where       PlayBooks_CollectionID  =   @Item_CollectionID
        and         OrganisationsID         =   @TargetOrgID
        and         WorkBookName            =   @WorkbookName

        ------------------------------------------------------------------------Workbooks_Assignments
        insert into ACE.Workbooks_Assignments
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
        from        ACE.PlayBooks_Collection_Questions q
        join        @Selected s on s.QuestionID = q.PlayBooks_Collection_QuestionsID
        where       q.Playbooks_CollectionID  =   @Item_CollectionID
        order by    q.pbqQOrder

    COMMIT

    select  WorkbooksID             =   @Item_WorkbookID,
            OrganisationsID         =   @TargetOrgID,
            WorkBookName            =   @WorkbookName,
            DueDate                 =   @inDueDate,
            SectionFilter           =   @SectionFilter,
            CategoryFilter          =   @CategoryFilter,
            ReferenceFilter         =   @ReferenceFilter,
            Assignments             =   (select count(*) from ACE.Workbooks_Assignments where WorkbooksID = @Item_WorkbookID)

END ----Collection to Workbook

return 0
GO



