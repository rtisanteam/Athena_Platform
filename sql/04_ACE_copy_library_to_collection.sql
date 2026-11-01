/*  AthenaCE - fix the Library -> Collection copy (CopyL2C) so an organisation gets its own Collection.
    Previous definition saved in backup_Playbooks_Library_Catalog_Manage_2026-10-31.sql.

    1. PlayBooks_Collection_Questions primary key now starts with Playbooks_CollectionID, so the same
       library playbook can be copied into more than one organisation's Collection.
    2. CopyL2C rewritten:
         exec ACE.Playbooks_Library_Catalog_Manage 'CopyL2C', <Playbooks_LibraryID>, <target org>, [<collection name>]
       - target org is an OrganisationsID or '/Name' (e.g. '/ACEDemo') and is required
       - collection name defaults to the library pbName; version is copied from the library
       - no longer deletes other Collections; errors if the organisation already has that name + version
       - question IDs are remapped so responses, categories and workflows point at the new
         Collection questions; categories / workflows are re-owned by the target organisation
       - copies pbQuestionPlain; runs in a single transaction
       REFRESH and CopyC2W are unchanged.
*/
SET XACT_ABORT ON;
GO

BEGIN TRAN;
DECLARE @pk sysname = (SELECT name FROM sys.key_constraints
                       WHERE parent_object_id = OBJECT_ID('ACE.PlayBooks_Collection_Questions') AND type = 'PK');
IF NOT EXISTS (SELECT 1 FROM sys.index_columns ic
               JOIN sys.indexes i ON i.object_id = ic.object_id AND i.index_id = ic.index_id AND i.is_primary_key = 1
               JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
               WHERE ic.object_id = OBJECT_ID('ACE.PlayBooks_Collection_Questions') AND c.name = 'Playbooks_CollectionID')
BEGIN
    IF EXISTS (SELECT 1 FROM ACE.PlayBooks_Collection_Questions WHERE Playbooks_CollectionID IS NULL)
        RAISERROR('Collection questions with no Playbooks_CollectionID exist - fix them before re-keying.', 16, 1);
    DECLARE @sql nvarchar(max) =
          N'ALTER TABLE ACE.PlayBooks_Collection_Questions DROP CONSTRAINT ' + QUOTENAME(@pk) + N';'
        + N'ALTER TABLE ACE.PlayBooks_Collection_Questions ALTER COLUMN Playbooks_CollectionID nvarchar(20) NOT NULL;'
        + N'ALTER TABLE ACE.PlayBooks_Collection_Questions ADD CONSTRAINT PK_PlayBooks_Collection_Questions'
        + N' PRIMARY KEY CLUSTERED (Playbooks_CollectionID, pbqSection, pbqQOrder, pbqQNumber, pbqQuestion);';
    EXEC sp_executesql @sql;
    PRINT 'Re-keyed PlayBooks_Collection_Questions';
END
COMMIT;
GO

CREATE OR ALTER PROCEDURE ACE.Playbooks_Library_Catalog_Manage (
        @inCmd      varchar(20),
        @inParm1    varchar(20)  = null,     -- REFRESH: n/a | CopyL2C: Playbooks_LibraryID | CopyC2W: Playbooks_CollectionID
        @inParm2    varchar(100) = null,     -- CopyL2C: target organisation (OrganisationsID or '/Name')
        @inParm3    varchar(60)  = null      -- CopyL2C: collection name (defaults to the library pbName)
)
as

/*----------  testing code
    select * from ACE.Playbooks_Library_Catalog
    select * from ACE.Playbooks_Collection

    exec ACE.Playbooks_Library_Catalog_Manage   'REFRESH'

    exec ACE.Playbooks_Library_Catalog_Manage   'CopyL2C',  'TZJ4U541826002', '/ACEDemo'

    exec ACE.Playbooks_Library_Catalog_Manage   'CopyC2W',  'TYBKV464284580'
*/

--[ChangeLog
--[Version          Date        Author          Description
--[1.0              01/01/23    Rab             Initial release version
--[1.1              31/10/26    Rab / Claude    CopyL2C: target organisation parameter, remapped question IDs,
--[                                             no longer clears other Collections, copies pbqQuestionPlain

set nocount on

declare     @Cmd                        varchar(20),
            @LibraryItemID              varchar(20),
            @QuestionItemID             varchar(20),
            @Item_CollectionID          varchar(20),
            @Item_WorkbookID            varchar(20),
            @TargetOrgID                varchar(20),
            @CollectionName             varchar(60),
            @CollectionVersion          varchar(10),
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
                        Created,        CreatedBy )
        select          StatusID,       @TargetOrgID,       @CollectionName,    pbVersion,      pbDescription,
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

---------------------------------------------------------------------------------------------------------------------- CopyC2W
if  @Cmd    =   'CopyC2W'  BEGIN  ----Collection to Workbook   (unchanged - still to be reworked)

    if @LibraryItemID   is not null BEGIN --- copy Collection to WorkBook

        ---- ###############Need to check if the item is there with the new name and error if it already exisit ###################################


        delete ACE.Workbooks
        DBCC CHECKIDENT([ACE.Workbooks], RESEED, 0)
        --reconfigure

        delete ACE.Workbooks_Assignments
        DBCC CHECKIDENT([ACE.Workbooks_Assignments], RESEED, 0)
        --reconfigure


        insert into ACE.Workbooks
                    (

                        StatusID,               OrganisationsID,        Playbooks_LibraryID,        PlayBooks_CollectionID,
                        WorkBookName,           pbDescription,
                        AssignedDate,           DueDate,                CompletionDate,
                        TotalQuestions,         CompletedQuestions,

                        Created,                CreatedBy
                    )
        select          StatusID,               OrganisationsID,        Playbooks_CollectionID,     PlayBooks_CollectionID,
                        'WorkBookName'          =   'NewName here',
                        pbDescription,
                        'AssignedDate'          =   getdate(),
                        'DueDate'               =   cast(null as datetime),
                        'CompletionDate'        =   cast(null as datetime),
                        'TotalQuestions'        =   cast(0 as int),
                        'CompletedQuestions'    =   cast(0 as int),

                        getdate(),              'System'
        from        ACE.Playbooks_Collection
        where       Playbooks_CollectionID      =       'TYBKV464284580' -----######


        insert into ATS_Workbooks_Assignments
                (   StatusID,           OrganisationsID,            WorkbooksID,            PlayBooks_Collection_QuestionsID,
                    pbqSection,         pbqSubSection,              pbqQNumber,             pbqQReference,
                    pbqQuestion,        pbqQuestionDescription,
                    Fileupload,         MultiAnswer,                ChoiceAnswer,

                    Created,            CreatedBy
                )
        select  StatusID,
                'OrganisationsID'       =   'TYBJT512715290',
                'ATS_WorkbooksID'       =   'TYBLG570047460',
                PlayBooks_Collection_QuestionsID,
                pbqSection,         pbqSubSection,              pbqQNumber,             'pbqQReference'='???',
                pbqQuestion,        pbqQuestionDescription,
                'Fileupload',       'MultiAnswer',              'ChoiceAnswer',

                    Created,            CreatedBy
        from        ACE.Playbooks_Collection_Questions
        where       Playbooks_CollectionID      =       'TYBKV464284580'  ----####

    END --- copy Collection to WorkBook

END ----Collection to Workbook

return 0
GO
