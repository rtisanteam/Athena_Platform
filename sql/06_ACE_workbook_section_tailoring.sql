/*  AthenaCE - tailor workbooks by section.
    Supersedes the procedure in 05_ACE_copy_collection_to_workbook.sql.

    Schema (mirrored in Transactions_Workbooks, which the MasterTrigger fills with SELECT *):
      Workbooks.SectionFilter varchar(1000) NULL - the sections a workbook was scoped to (NULL = all).

    Usage:
      exec ACE.Playbooks_Library_Catalog_Manage 'ListSections', <Playbooks_CollectionID>
          - lists the collection's sections with their short code and question count

      exec ACE.Playbooks_Library_Catalog_Manage 'CopyC2W', <Playbooks_CollectionID> [, <workbook name>]
                                               [, @inDueDate = 'yyyy-mm-dd'] [, @inSections = 'A.5,A.8']
          - @inSections is a comma-separated list of section codes (the text before the first space,
            e.g. 4, 10, A.5) or full section names (e.g. 'A.6 People controls'); spaces around commas are ignored
          - omitted / empty = every question in the collection
          - any entry that matches no section in the collection stops the copy with an error naming it
    Safe to re-run.
*/
SET XACT_ABORT ON;
GO

IF COL_LENGTH('ACE.Workbooks', 'SectionFilter') IS NULL
    ALTER TABLE ACE.Workbooks ADD SectionFilter varchar(1000) NULL;
IF COL_LENGTH('ACE.Transactions_Workbooks', 'SectionFilter') IS NULL
    ALTER TABLE ACE.Transactions_Workbooks ADD SectionFilter varchar(1000) NULL;
GO
CREATE OR ALTER PROCEDURE ACE.Playbooks_Library_Catalog_Manage (
        @inCmd      varchar(20),
        @inParm1    varchar(20)  = null,     -- REFRESH: n/a | CopyL2C: Playbooks_LibraryID | CopyC2W, ListSections: Playbooks_CollectionID
        @inParm2    varchar(100) = null,     -- CopyL2C: target organisation (OrganisationsID or '/Name') | CopyC2W: workbook name
        @inParm3    varchar(60)  = null,     -- CopyL2C: collection name (defaults to the library pbName)
        @inDueDate  datetime     = null,     -- CopyC2W: workbook due date
        @inSections varchar(1000)= null      -- CopyC2W: comma-separated section codes / names to include (null = all)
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

        ------------------------------------------------------------------------Playbooks_Collection (ID set by trigger)
        insert into ACE.Playbooks_Collection
                    (   StatusID,       OrganisationsID,    pbName,             pbVersion,      pbDescription,
                        Playbooks_LibraryID,                Created,            CreatedBy )
        select          StatusID,       @TargetOrgID,       @CollectionName,    pbVersion,      pbDescription,
                        Playbooks_LibraryID,                @Now,               'System'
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
                        Created,        CreatedBy )
        select          StatusID,       @Item_CollectionID,         pbqSection,     pbqSubSection,      pbqQOrder,
                        pbqQNumber,     pbqQuestion,                pbqQuestionDescription,             pbqQuestionPlain,
                        @Now,           'System'
        from        ACE.PlayBooks_Library_Questions
        where       Playbooks_LibraryID     =   @LibraryItemID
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
                        pbqrIsRequired, Created,                            CreatedBy )
        select          r.StatusID,     m.CollectionQuestionID,             r.pbqrOrder,    r.pbqrResponse,
                        r.pbqrIsRequired, @Now,                             'System'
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

    ------------------------------------------------------------------------choose questions (all, or the requested sections)
    declare @Wanted     table ( Token varchar(200) primary key, Ord int )
    declare @Selected   table ( QuestionID nvarchar(20) primary key )
    declare @Unknown        varchar(1000),
            @SectionFilter  varchar(1000)

    insert into @Wanted
    select  trim(value), min(ordinal)
    from    string_split(@inSections, ',', 1)
    where   trim(value) <> ''
    group by trim(value)

    if exists (select 1 from @Wanted) BEGIN

        select  @Unknown    =   string_agg(w.Token, ', ') within group (order by w.Ord)
        from    @Wanted w
        where   not exists (    select 1 from ACE.PlayBooks_Collection_Questions q
                                where  q.Playbooks_CollectionID = @Item_CollectionID
                                and    w.Token in ( q.pbqSection, left(q.pbqSection, charindex(' ', q.pbqSection + ' ') - 1) ) )

        if @Unknown is not null BEGIN
            raiserror('Section(s) not found in collection %s: %s. Use ListSections to see the codes.', 16, 1, @Item_CollectionID, @Unknown)
            return 1
        END

        insert into @Selected
        select  q.PlayBooks_Collection_QuestionsID
        from    ACE.PlayBooks_Collection_Questions q
        where   q.Playbooks_CollectionID = @Item_CollectionID
        and     exists ( select 1 from @Wanted w
                         where  w.Token in ( q.pbqSection, left(q.pbqSection, charindex(' ', q.pbqSection + ' ') - 1) ) )

        select  @SectionFilter  =   string_agg(Token, ', ') within group (order by Ord)
        from    @Wanted
    END
    ELSE BEGIN
        insert into @Selected
        select  PlayBooks_Collection_QuestionsID
        from    ACE.PlayBooks_Collection_Questions
        where   Playbooks_CollectionID  =   @Item_CollectionID
    END

    select  @TotalQuestions     =   count(*)    from    @Selected

    if @TotalQuestions = 0 BEGIN
        raiserror('Collection %s has no questions.', 16, 1, @Item_CollectionID)
        return 1
    END

    BEGIN TRAN

        ------------------------------------------------------------------------Workbooks (ID set by trigger)
        insert into ACE.Workbooks
                    (   StatusID,           OrganisationsID,        Playbooks_LibraryID,        PlayBooks_CollectionID,
                        WorkBookName,       pbDescription,
                        AssignedDate,       DueDate,                CompletionDate,
                        TotalQuestions,     CompletedQuestions,     SectionFilter,
                        Created,            CreatedBy )
        select          StatusID,           OrganisationsID,        Playbooks_LibraryID,        Playbooks_CollectionID,
                        @WorkbookName,      pbDescription,
                        @Now,               @inDueDate,             null,
                        @TotalQuestions,    0,                      @SectionFilter,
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
                        Fileupload,         MultiAnswer,                ChoiceAnswer,
                        Created,            CreatedBy )
        select          StatusID,           @TargetOrgID,               @Item_WorkbookID,       PlayBooks_Collection_QuestionsID,
                        pbqSection,         pbqSubSection,              pbqQOrder,              pbqQNumber,
                        pbqQuestion,        pbqQuestionDescription,     pbqQuestionPlain,
                        null,               null,                       null,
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
            SectionFilter           =   isnull(@SectionFilter, '(all)'),
            Assignments             =   (select count(*) from ACE.Workbooks_Assignments where WorkbooksID = @Item_WorkbookID)

END ----Collection to Workbook

return 0
GO
