/*  33_ACE_library_store.sql - the library as a store

    1. PUBLISH   An organisation publishes a playbook from its collection (process only: questions, answers, categories,
                 RACI - never its groups, justifications or workbook answers) with a listing and prices:
                     EXEC ACE.Library_Publish @inCollectionID, @inName, @inSummary, @inListing,
                                              @inDownloadPrice = 10, @inExecutionPrice = 50 [, @inUpgradePrice] [, @inVersion]
                 Publishing again under the same name is a new version: the old one becomes Superseded and every
                 organisation using an older version gets a notification.
                 A collection copied from another organisation's priced playbook cannot be published (it is their work).
    2. BUY       Library_Store_Manage 'BUY' records a purchase at the listed price. Free: the playbook is copied into the
                 buyer's collection at once. Priced: the portal takes payment with Stripe ('CHECKOUT' records the Stripe
                 session), the payment service confirms it ('PAID'), and the copy is made then.
                 Buying a newer version of a playbook you hold is an UPGRADE (upgrade price): the old collection is retired.
    3. EXECUTE   Library_Store_Manage 'EXECUTE' starts a workbook from a collection. Each workbook is one use, charged at
                 the execution price (free for the publisher's own organisation), paid the same way.
    4. TRACKING  Downloads, upgrades, uses (workbooks), revenue, ratings, recommendations and referrals per playbook:
                 ACE.Library_Store_View; feedback with 'FEEDBACK'.
    5. VERSIONS  Notifications of new versions: Portal_Library_Notifications; 'NOTIFICATION' marks them read / dismissed.

    The copy procedures enforce this: CopyL2C of another organisation's priced playbook, and CopyC2W from a priced or
    retired collection, are refused unless they come from the store (a "store check" added to the catalog procedure).
    Amounts are in pounds (pbCurrency GBP); the portal converts to pence for Stripe.
    Safe to run again.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

---------------------------------------------------------------------------------------------- listing columns
-- added to the table and to its Transactions_ archive in the same order (the MasterTrigger archives with SELECT *)
DECLARE @cols TABLE (Ord int, Tbl sysname, Col sysname, Def nvarchar(200), DefaultValue nvarchar(50));
INSERT @cols VALUES
 (1, 'Playbooks_Library',    'pbListingStatus',      'varchar(20) NULL',     '''Published'''),
 (2, 'Playbooks_Library',    'pbSummary',            'varchar(400) NULL',    NULL),
 (3, 'Playbooks_Library',    'pbListing',            'nvarchar(max) NULL',   NULL),
 (4, 'Playbooks_Library',    'pbDownloadPrice',      'decimal(10,2) NULL',   '0'),
 (5, 'Playbooks_Library',    'pbExecutionPrice',     'decimal(10,2) NULL',   '0'),
 (6, 'Playbooks_Library',    'pbUpgradePrice',       'decimal(10,2) NULL',   '0'),
 (7, 'Playbooks_Library',    'pbCurrency',           'char(3) NULL',         '''GBP'''),
 (8, 'Playbooks_Library',    'pbSourceCollectionID', 'nvarchar(20) NULL',    NULL),
 (9, 'Playbooks_Library',    'pbPublished',          'datetime NULL',        NULL),
 (10,'Playbooks_Library',    'pbPublishedBy',        'varchar(60) NULL',     NULL),
 (11,'Playbooks_Collection', 'pbRetired',            'datetime NULL',        NULL),
 (12,'Playbooks_Collection', 'pbRetiredReason',      'varchar(200) NULL',    NULL),
 (13,'Playbooks_Collection', 'pbReplacedByID',       'nvarchar(20) NULL',    NULL);

DECLARE @o int, @t sysname, @c sysname, @d nvarchar(200), @v nvarchar(50), @sql nvarchar(max);
DECLARE cc CURSOR LOCAL FAST_FORWARD FOR SELECT Ord, Tbl, Col, Def, DefaultValue FROM @cols ORDER BY Ord;
OPEN cc; FETCH NEXT FROM cc INTO @o, @t, @c, @d, @v;
WHILE @@FETCH_STATUS = 0 BEGIN
    IF COL_LENGTH('ACE.' + @t, @c) IS NULL BEGIN
        SET @sql = N'ALTER TABLE ACE.' + QUOTENAME(@t) + N' ADD ' + QUOTENAME(@c) + N' ' + @d
                 + CASE WHEN @v IS NULL THEN N'' ELSE N' CONSTRAINT ' + QUOTENAME('DF_' + @t + '_' + @c) + N' DEFAULT ' + @v + N' WITH VALUES' END;
        EXEC (@sql);
    END
    IF COL_LENGTH('ACE.Transactions_' + @t, @c) IS NULL BEGIN
        SET @sql = N'ALTER TABLE ACE.' + QUOTENAME('Transactions_' + @t) + N' ADD ' + QUOTENAME(@c) + N' ' + @d;
        EXEC (@sql);
    END
    FETCH NEXT FROM cc INTO @o, @t, @c, @d, @v;
END
CLOSE cc; DEALLOCATE cc;

-- the archive must still line up with its table (Transactions_ = ActionType, ActionDate, ArchiveFromTable, then the table's columns)
IF EXISTS (SELECT 1 FROM sys.columns b
           WHERE b.object_id IN (OBJECT_ID('ACE.Playbooks_Library'), OBJECT_ID('ACE.Playbooks_Collection'))
           AND NOT EXISTS (SELECT 1 FROM sys.columns a
                           WHERE a.object_id = OBJECT_ID('ACE.Transactions_' + OBJECT_NAME(b.object_id))
                           AND a.name = b.name AND a.column_id = b.column_id + 3))
    RAISERROR('Transactions_ columns no longer line up with Playbooks_Library / Playbooks_Collection.', 16, 1);
GO

UPDATE ACE.Playbooks_Library SET pbPublished = Created WHERE pbPublished IS NULL AND pbListingStatus = 'Published';
GO

---------------------------------------------------------------------------------------------- store tables
IF OBJECT_ID('ACE.Library_Purchases') IS NULL
CREATE TABLE ACE.Library_Purchases (
    ID                          bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Library_Purchases PRIMARY KEY,
    OrganisationsID             nvarchar(20)  NOT NULL,     -- buyer
    Playbooks_LibraryID         nvarchar(20)  NOT NULL,
    PublisherOrganisationsID    nvarchar(20)  NOT NULL,
    PurchaseType                varchar(20)   NOT NULL CONSTRAINT CK_Library_Purchases_Type CHECK (PurchaseType IN ('Download','Upgrade')),
    Amount                      decimal(10,2) NOT NULL,
    Currency                    char(3)       NOT NULL,
    lpStatus                    varchar(20)   NOT NULL CONSTRAINT CK_Library_Purchases_Status
                                    CHECK (lpStatus IN ('AwaitingPayment','Paid','Free','Failed','Cancelled','Refunded')),
    CollectionTitle             varchar(100)  NULL,
    ReferredByOrganisationsID   nvarchar(20)  NULL,
    StripeCheckoutID            varchar(255)  NULL,
    StripePaymentID             varchar(255)  NULL,
    Playbooks_CollectionID      nvarchar(20)  NULL,         -- the buyer's copy, once made
    RequestedBy                 varchar(60)   NULL,
    Requested                   datetime      NOT NULL,
    PaidDate                    datetime      NULL,
    Completed                   datetime      NULL,
    Notes                       varchar(400)  NULL
);
GO
IF OBJECT_ID('ACE.Library_Executions') IS NULL
CREATE TABLE ACE.Library_Executions (
    ID                          bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Library_Executions PRIMARY KEY,
    OrganisationsID             nvarchar(20)  NOT NULL,
    Playbooks_LibraryID         nvarchar(20)  NOT NULL,
    PublisherOrganisationsID    nvarchar(20)  NOT NULL,
    Playbooks_CollectionID      nvarchar(20)  NOT NULL,
    Amount                      decimal(10,2) NOT NULL,
    Currency                    char(3)       NOT NULL,
    leStatus                    varchar(20)   NOT NULL CONSTRAINT CK_Library_Executions_Status
                                    CHECK (leStatus IN ('AwaitingPayment','Paid','Free','Failed','Cancelled','Refunded')),
    WorkbookRequest             nvarchar(max) NOT NULL,     -- JSON: the workbook to create once paid
    StripeCheckoutID            varchar(255)  NULL,
    StripePaymentID             varchar(255)  NULL,
    WorkbooksID                 nvarchar(20)  NULL,
    RequestedBy                 varchar(60)   NULL,
    Requested                   datetime      NOT NULL,
    PaidDate                    datetime      NULL,
    Completed                   datetime      NULL,
    Notes                       varchar(400)  NULL
);
GO
IF OBJECT_ID('ACE.Library_Feedback') IS NULL
CREATE TABLE ACE.Library_Feedback (
    ID                          bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Library_Feedback PRIMARY KEY,
    OrganisationsID             nvarchar(20)  NOT NULL,
    Playbooks_LibraryID         nvarchar(20)  NOT NULL,
    Rating                      tinyint       NOT NULL CONSTRAINT CK_Library_Feedback_Rating CHECK (Rating BETWEEN 1 AND 5),
    WouldRecommend              bit           NULL,
    Comment                     nvarchar(2000) NULL,
    GivenBy                     varchar(60)   NULL,
    Given                       datetime      NOT NULL,
    Modified                    datetime      NULL,
    CONSTRAINT UQ_Library_Feedback UNIQUE (OrganisationsID, Playbooks_LibraryID)
);
GO
IF OBJECT_ID('ACE.Library_Notifications') IS NULL
CREATE TABLE ACE.Library_Notifications (
    ID                          bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_Library_Notifications PRIMARY KEY,
    OrganisationsID             nvarchar(20)  NOT NULL,
    Playbooks_LibraryID         nvarchar(20)  NOT NULL,     -- the new version
    PreviousLibraryID           nvarchar(20)  NULL,         -- the version the organisation has
    Playbooks_CollectionID      nvarchar(20)  NULL,         -- the organisation's collection of it
    Message                     nvarchar(400) NOT NULL,
    lnStatus                    varchar(20)   NOT NULL CONSTRAINT CK_Library_Notifications_Status
                                    CHECK (lnStatus IN ('New','Read','Dismissed','Actioned')),
    Created                     datetime      NOT NULL,
    ReadBy                      varchar(60)   NULL,
    ReadDate                    datetime      NULL
);
GO

---------------------------------------------------------------------------------------------- Session_OrgOf v1.1
CREATE OR ALTER FUNCTION ACE.Session_OrgOf (@inKind varchar(20), @inValue varchar(100))
RETURNS nvarchar(20)
AS
--[Purpose : the organisation an object belongs to (Org = code / ID / '/Name', Collection, Workbook, Assignment, Login,
--[          Library = the publisher, Purchase / Execution / Notification = the buying organisation)
--[Version 1.1  01/11/26  Rab / Claude  Library, Purchase, Execution, Notification
BEGIN
    IF @inValue IS NULL RETURN NULL;
    RETURN CASE @inKind
        WHEN 'Org'          THEN ACE.GETOrganisationID('GETID', @inValue)
        WHEN 'Collection'   THEN (SELECT OrganisationsID FROM ACE.Playbooks_Collection   WHERE Playbooks_CollectionID  = @inValue)
        WHEN 'Workbook'     THEN (SELECT OrganisationsID FROM ACE.Workbooks              WHERE WorkbooksID             = @inValue)
        WHEN 'Assignment'   THEN (SELECT OrganisationsID FROM ACE.Workbooks_Assignments  WHERE Workbooks_AssignmentsID = @inValue)
        WHEN 'Login'        THEN (SELECT OrganisationsID FROM ACE.Logins                 WHERE LoginsID                = @inValue)
        WHEN 'Library'      THEN (SELECT OrganisationsID FROM ACE.Playbooks_Library      WHERE Playbooks_LibraryID     = @inValue)
        WHEN 'Purchase'     THEN (SELECT OrganisationsID FROM ACE.Library_Purchases      WHERE ID = TRY_CAST(@inValue AS bigint))
        WHEN 'Execution'    THEN (SELECT OrganisationsID FROM ACE.Library_Executions     WHERE ID = TRY_CAST(@inValue AS bigint))
        WHEN 'Notification' THEN (SELECT OrganisationsID FROM ACE.Library_Notifications  WHERE ID = TRY_CAST(@inValue AS bigint))
    END;
END
GO

---------------------------------------------------------------------------------------------- prices and the store check
CREATE OR ALTER FUNCTION ACE.Library_ExecutionPrice (@inCollectionID varchar(20))
RETURNS decimal(10,2)
AS
--[Purpose : the charge for one workbook from this collection (0 for the publisher's own organisation or a free playbook)
--[Version 1.0  01/11/26  Rab / Claude
BEGIN
    RETURN ISNULL((SELECT CASE WHEN l.OrganisationsID = c.OrganisationsID THEN 0 ELSE ISNULL(l.pbExecutionPrice, 0) END
                   FROM   ACE.Playbooks_Collection c
                   JOIN   ACE.Playbooks_Library    l ON l.Playbooks_LibraryID = c.Playbooks_LibraryID
                   WHERE  c.Playbooks_CollectionID = @inCollectionID), 0);
END
GO

CREATE OR ALTER FUNCTION ACE.Library_StoreCheck (@inCmd varchar(20), @inParm1 varchar(20), @inParm2 varchar(100))
RETURNS varchar(400)
AS
--[Purpose : NULL when the catalog copy may go ahead, else why not. CopyL2C of another organisation's playbook needs it
--[          to be Published, and if priced, bought through the store; CopyC2W needs an active collection, and if
--[          priced, a paid use from the store. The store sets SESSION_CONTEXT ACE.PurchaseCredit / ACE.ExecutionCredit.
--[Version 1.0  01/11/26  Rab / Claude
BEGIN
    DECLARE @Owner nvarchar(20), @Status varchar(20), @Priced bit, @Target nvarchar(20), @Retired datetime, @Replaced nvarchar(20);

    IF @inCmd = 'CopyL2C' BEGIN
        SELECT @Owner = OrganisationsID, @Status = ISNULL(pbListingStatus, 'Published'),
               @Priced = CASE WHEN ISNULL(pbDownloadPrice, 0) > 0 OR ISNULL(pbUpgradePrice, 0) > 0 THEN 1 ELSE 0 END
        FROM   ACE.Playbooks_Library WHERE Playbooks_LibraryID = @inParm1;
        SET @Target = ACE.GETOrganisationID('GETID', @inParm2);
        IF @Owner IS NULL OR @Target IS NULL OR @Target = @Owner RETURN NULL;
        IF ISNULL(CAST(SESSION_CONTEXT(N'ACE.PurchaseCredit') AS varchar(20)), '') = @inParm1 RETURN NULL;
        IF @Status <> 'Published' RETURN 'That playbook is not available in the library.';
        IF @Priced = 1 RETURN 'That playbook is sold in the library store - buy it with Library_Store_Manage ''BUY''.';
        RETURN NULL;
    END

    IF @inCmd = 'CopyC2W' BEGIN
        SELECT @Retired = pbRetired, @Replaced = pbReplacedByID FROM ACE.Playbooks_Collection WHERE Playbooks_CollectionID = @inParm1;
        IF @Retired IS NOT NULL RETURN CONCAT('That collection was retired on ', CONVERT(varchar(10), @Retired, 103),
                                              ' - use its replacement ', @Replaced, '.');
        IF ACE.Library_ExecutionPrice(@inParm1) > 0
           AND ISNULL(CAST(SESSION_CONTEXT(N'ACE.ExecutionCredit') AS varchar(20)), '') <> @inParm1
            RETURN 'Each workbook from this playbook is charged - start it with Library_Store_Manage ''EXECUTE''.';
    END
    RETURN NULL;
END
GO

---------------------------------------------------------------------------------------------- notifications of a new version
CREATE OR ALTER PROCEDURE ACE.Library_NotifyNewVersion (@inLibraryID varchar(20))
as
--[Purpose : notify every other organisation holding an active collection of an older version of this playbook
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
insert into ACE.Library_Notifications (OrganisationsID, Playbooks_LibraryID, PreviousLibraryID, Playbooks_CollectionID, Message, lnStatus, Created)
select  c.OrganisationsID, n.Playbooks_LibraryID, c.Playbooks_LibraryID, c.Playbooks_CollectionID,
        concat('Version ', n.pbVersion, ' of "', n.pbName, '" by ', p.oName, ' is available (you have version ', o.pbVersion,
               '). Getting it gives you a new collection to start your workbooks from; your current collection is then retired.'),
        'New', getdate()
from    ACE.Playbooks_Library       n
join    ACE.Organisations           p   on  p.OrganisationsID = n.OrganisationsID
join    ACE.Playbooks_Library       o   on  o.OrganisationsID = n.OrganisationsID and o.pbName = n.pbName and o.ID < n.ID
join    ACE.Playbooks_Collection    c   on  c.Playbooks_LibraryID = o.Playbooks_LibraryID and c.pbRetired is null
where   n.Playbooks_LibraryID = @inLibraryID
and     c.OrganisationsID <> n.OrganisationsID
and     not exists (select 1 from ACE.Library_Notifications x
                    where x.OrganisationsID = c.OrganisationsID and x.Playbooks_LibraryID = n.Playbooks_LibraryID
                    and x.Playbooks_CollectionID = c.Playbooks_CollectionID)
return @@rowcount
GO

---------------------------------------------------------------------------------------------- PUBLISH (collection -> library)
CREATE OR ALTER PROCEDURE ACE.Library_Publish (
        @inCollectionID     varchar(20),
        @inName             varchar(60)    = null,  -- store name (default: the collection title); same name = new version
        @inSummary          varchar(400)   = null,  -- one-line description for the store list
        @inListing          nvarchar(max)  = null,  -- the full description: purpose, who it is for, what it covers
        @inDownloadPrice    decimal(10,2)  = 0,     -- charge to get a copy
        @inExecutionPrice   decimal(10,2)  = 0,     -- charge for each workbook
        @inUpgradePrice     decimal(10,2)  = 0,     -- charge to move from an earlier version
        @inCurrency         char(3)        = 'GBP',
        @inVersion          varchar(10)    = null,  -- default: next whole version (1.0, 2.0, ...)
        @inPrivate          bit            = 0,     -- 1 = save without listing it in the store
        @inBy               varchar(60)    = 'System'
)
as
--[Purpose : publish a playbook from a collection into the library (process only - no answers or organisation data)
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
---- security check (ACE.Security_Permissions; portal connections only)
declare @SecError varchar(400) = ACE.Session_Check('Library_Publish', 'PUBLISH', ACE.Session_OrgOf('Collection', @inCollectionID), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'ACE.UserID') as varchar(60)), @inBy)

set nocount on
set xact_abort on
declare @Org nvarchar(20), @SrcLib nvarchar(20), @Name varchar(60), @Desc varchar(4000), @Retired datetime,
        @Prev varchar(10), @Version varchar(10), @LibID nvarchar(20), @Status varchar(20), @Now datetime = getdate(),
        @Notified int = 0, @Count int

select  @Org = OrganisationsID, @SrcLib = Playbooks_LibraryID, @Desc = pbDescription, @Retired = pbRetired,
        @Name = left(coalesce(nullif(trim(@inName), ''), pbTitle, pbName), 60)
from    ACE.Playbooks_Collection where Playbooks_CollectionID = @inCollectionID
if @Org is null BEGIN raiserror('Collection %s not found.', 16, 1, @inCollectionID); return 1; END
if @Retired is not null BEGIN raiserror('That collection has been retired.', 16, 1); return 1; END
if isnull(@inDownloadPrice, 0) < 0 or isnull(@inExecutionPrice, 0) < 0 or isnull(@inUpgradePrice, 0) < 0 BEGIN
    raiserror('Prices cannot be negative.', 16, 1); return 1;
END
if not exists (select 1 from ACE.PlayBooks_Collection_Questions where Playbooks_CollectionID = @inCollectionID) BEGIN
    raiserror('That collection has no questions.', 16, 1); return 1;
END

-- someone else's priced playbook cannot be republished
if exists ( select 1 from ACE.Playbooks_Library s
            join   ACE.Playbooks_Library f on f.OrganisationsID = s.OrganisationsID and f.pbName = s.pbName
            where  s.Playbooks_LibraryID = @SrcLib and s.OrganisationsID <> @Org
            and    (isnull(f.pbDownloadPrice, 0) > 0 or isnull(f.pbExecutionPrice, 0) > 0 or isnull(f.pbUpgradePrice, 0) > 0) ) BEGIN
    raiserror('This collection comes from another organisation''s paid playbook, so it cannot be published.', 16, 1); return 1;
END

select top 1 @Prev = pbVersion from ACE.Playbooks_Library where OrganisationsID = @Org and pbName = @Name order by ID desc
set @Version = coalesce(nullif(trim(@inVersion), ''),
                        case when @Prev is null then '1.0'
                             else concat(floor(try_cast(@Prev as decimal(9,2))) + 1, '.0') end)
if @Version = '.0' or @Version is null BEGIN raiserror('Give @inVersion (the last version, %s, is not a number).', 16, 1, @Prev); return 1; END
if exists (select 1 from ACE.Playbooks_Library where OrganisationsID = @Org and pbName = @Name and pbVersion = @Version) BEGIN
    raiserror('Version %s of "%s" is already in the library.', 16, 1, @Version, @Name); return 1;
END
set @Status = case when @inPrivate = 1 then 'Private' else 'Published' end

BEGIN TRAN
    insert into ACE.Playbooks_Library
            (StatusID, OrganisationsID, pbName, pbVersion, pbDescription, Created, CreatedBy,
             pbListingStatus, pbSummary, pbListing, pbDownloadPrice, pbExecutionPrice, pbUpgradePrice, pbCurrency,
             pbSourceCollectionID, pbPublished, pbPublishedBy)
    select  StatusID, @Org, @Name, @Version, @Desc, @Now, left(@inBy, 20),
            @Status, @inSummary, @inListing, isnull(@inDownloadPrice, 0), isnull(@inExecutionPrice, 0), isnull(@inUpgradePrice, 0),
            isnull(@inCurrency, 'GBP'), @inCollectionID, case when @Status = 'Published' then @Now end, @inBy
    from    ACE.Playbooks_Collection where Playbooks_CollectionID = @inCollectionID

    select @LibID = Playbooks_LibraryID from ACE.Playbooks_Library where OrganisationsID = @Org and pbName = @Name and pbVersion = @Version

    insert into ACE.PlayBooks_Library_Questions
            (StatusID, Playbooks_LibraryID, pbqSection, pbqSubSection, pbqQOrder, pbqQNumber, pbqQuestion,
             pbqQuestionDescription, pbqQuestionPlain, pbqGroupName, Created, CreatedBy)
    select  StatusID, @LibID, pbqSection, pbqSubSection, pbqQOrder, pbqQNumber, pbqQuestion,
            pbqQuestionDescription, pbqQuestionPlain, pbqGroupName, @Now, left(@inBy, 20)
    from    ACE.PlayBooks_Collection_Questions where Playbooks_CollectionID = @inCollectionID
    order by pbqQOrder

    declare @Map table (CollectionQuestionID varchar(20) primary key, LibraryQuestionID varchar(20) not null)
    insert into @Map
    select  cq.PlayBooks_Collection_QuestionsID, lq.PlayBooks_Library_QuestionsID
    from    ACE.PlayBooks_Collection_Questions cq
    join    ACE.PlayBooks_Library_Questions    lq
        on  lq.Playbooks_LibraryID = @LibID and lq.pbqSection = cq.pbqSection and lq.pbqQOrder = cq.pbqQOrder
        and lq.pbqQNumber = cq.pbqQNumber and lq.pbqQuestion = cq.pbqQuestion
    where   cq.Playbooks_CollectionID = @inCollectionID
    select @Count = count(*) from ACE.PlayBooks_Collection_Questions where Playbooks_CollectionID = @inCollectionID
    if (select count(*) from @Map) <> @Count BEGIN
        rollback; raiserror('Could not match every question to its library copy - nothing was published.', 16, 1); return 1;
    END

    insert into ACE.PlayBooks_Library_Questions_Responses
            (StatusID, PlayBooks_Library_QuestionsID, pbqrOrder, pbqrResponse, pbqrIsRequired, pbqrScore, pbqrKeywordsID, Created, CreatedBy)
    select  r.StatusID, m.LibraryQuestionID, r.pbqrOrder, r.pbqrResponse, r.pbqrIsRequired, r.pbqrScore, r.pbqrKeywordsID, @Now, left(@inBy, 20)
    from    ACE.PlayBooks_Collection_Questions_Responses r join @Map m on m.CollectionQuestionID = r.PlayBooks_Collection_QuestionsID

    insert into ACE.PlayBooks_Library_Questions_Categories
            (StatusID, OrganisationsID, PlayBooks_Library_QuestionsID, pbqcCategoryName, Created, CreatedBy)
    select  c.StatusID, @Org, m.LibraryQuestionID, c.pbqcCategoryName, @Now, left(@inBy, 20)
    from    ACE.PlayBooks_Collection_Questions_Categories c join @Map m on m.CollectionQuestionID = c.PlayBooks_Collection_QuestionsID

    insert into ACE.PlayBooks_Library_Questions_Workflows
            (StatusID, OrganisationsID, PlayBooks_Library_QuestionsID, pbqwResponsible, pbqwAccountable, pbqwCommunicated, pbqwInformed, Created, CreatedBy)
    select  w.StatusID, @Org, m.LibraryQuestionID, w.pbqwResponsible, w.pbqwAccountable, w.pbqwCommunicated, w.pbqwInformed, @Now, left(@inBy, 20)
    from    ACE.PlayBooks_Collection_Questions_Workflows w join @Map m on m.CollectionQuestionID = w.PlayBooks_Collection_QuestionsID

    if @Status = 'Published'
        update ACE.Playbooks_Library set pbListingStatus = 'Superseded', Modified = @Now, ModifiedBy = left(@inBy, 20)
        where  OrganisationsID = @Org and pbName = @Name and Playbooks_LibraryID <> @LibID and pbListingStatus = 'Published'
COMMIT

if @Status = 'Published' exec @Notified = ACE.Library_NotifyNewVersion @LibID

select  Playbooks_LibraryID = @LibID, Name = @Name, Version = @Version, ListingStatus = @Status,
        Questions = @Count, OrganisationsNotified = @Notified
return 0
GO

---------------------------------------------------------------------------------------------- completing a purchase / an execution
CREATE OR ALTER PROCEDURE ACE.Library_CompletePurchase (@inPurchaseID bigint)
as
--[Purpose : copy a free or paid purchase into the buyer's collection; an upgrade retires the buyer's older collection
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Lib nvarchar(20), @Type varchar(20), @Title varchar(100), @Col nvarchar(20), @Version varchar(10)
declare @C8 table (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max))

select  @Org = p.OrganisationsID, @Lib = p.Playbooks_LibraryID, @Type = p.PurchaseType, @Title = p.CollectionTitle, @Version = l.pbVersion
from    ACE.Library_Purchases p join ACE.Playbooks_Library l on l.Playbooks_LibraryID = p.Playbooks_LibraryID
where   p.ID = @inPurchaseID and p.lpStatus in ('Paid', 'Free') and p.Playbooks_CollectionID is null
if @Org is null return 0    -- nothing to do (already completed, or not paid)

begin try
    exec sp_set_session_context N'ACE.PurchaseCredit', @Lib
    BEGIN TRAN
        insert @C8 exec ACE.Playbooks_Library_Catalog_Manage 'CopyL2C', @Lib, @Org, @inTitle = @Title
        select top 1 @Col = c1 from @C8

        update ACE.Library_Purchases set Playbooks_CollectionID = @Col, Completed = getdate() where ID = @inPurchaseID

        if @Type = 'Upgrade'
            update  c
            set     pbRetired = getdate(), pbRetiredReason = concat('Replaced by version ', @Version), pbReplacedByID = @Col,
                    Modified = getdate(), ModifiedBy = 'Store'
            from    ACE.Playbooks_Collection c
            join    ACE.Playbooks_Library    o on o.Playbooks_LibraryID = c.Playbooks_LibraryID
            join    ACE.Playbooks_Library    n on n.Playbooks_LibraryID = @Lib
                                              and o.OrganisationsID = n.OrganisationsID and o.pbName = n.pbName and o.ID < n.ID
            where   c.OrganisationsID = @Org and c.pbRetired is null

        update  ACE.Library_Notifications set lnStatus = 'Actioned', ReadDate = isnull(ReadDate, getdate())
        where   OrganisationsID = @Org and Playbooks_LibraryID = @Lib and lnStatus in ('New', 'Read')
    COMMIT
    exec sp_set_session_context N'ACE.PurchaseCredit', null
end try
begin catch
    if @@trancount > 0 rollback
    exec sp_set_session_context N'ACE.PurchaseCredit', null;
    throw
end catch
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Library_CompleteExecution (@inExecutionID bigint)
as
--[Purpose : create the workbook for a free or paid use
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Col nvarchar(20), @Req nvarchar(max), @WB nvarchar(20)
declare @C8 table (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max))

select  @Col = Playbooks_CollectionID, @Req = WorkbookRequest
from    ACE.Library_Executions where ID = @inExecutionID and leStatus in ('Paid', 'Free') and WorkbooksID is null
if @Col is null return 0

declare @Name varchar(100)      = json_value(@Req, '$.WorkbookName'),
        @Due datetime           = try_cast(json_value(@Req, '$.DueDate') as datetime),
        @Start datetime         = try_cast(json_value(@Req, '$.StartDate') as datetime),
        @Sections varchar(1000) = json_value(@Req, '$.Sections'),
        @Categories varchar(1000) = json_value(@Req, '$.Categories'),
        @References varchar(4000) = json_value(@Req, '$.References'),
        @Exclude varchar(4000)  = json_value(@Req, '$.ExcludeReferences'),
        @Reason varchar(4000)   = json_value(@Req, '$.ExclusionReason')

begin try
    exec sp_set_session_context N'ACE.ExecutionCredit', @Col
    BEGIN TRAN
        insert @C8 exec ACE.Playbooks_Library_Catalog_Manage 'CopyC2W', @Col, @Name,
                    @inDueDate = @Due, @inSections = @Sections, @inCategories = @Categories, @inReferences = @References,
                    @inExcludeReferences = @Exclude, @inExclusionReason = @Reason, @inStartDate = @Start
        select top 1 @WB = c1 from @C8
        update ACE.Library_Executions set WorkbooksID = @WB, Completed = getdate() where ID = @inExecutionID
    COMMIT
    exec sp_set_session_context N'ACE.ExecutionCredit', null
end try
begin catch
    if @@trancount > 0 rollback
    exec sp_set_session_context N'ACE.ExecutionCredit', null;
    throw
end catch
return 0
GO

---------------------------------------------------------------------------------------------- views
CREATE OR ALTER VIEW ACE.Library_Store_View
as
select      l.Playbooks_LibraryID,
            PublisherOrganisationsID = l.OrganisationsID,
            Publisher           =   o.oName,
            Name                =   l.pbName,
            Version             =   l.pbVersion,
            ListingStatus       =   isnull(l.pbListingStatus, 'Published'),
            IsLatestVersion     =   cast(case when exists (select 1 from ACE.Playbooks_Library n
                                                           where n.OrganisationsID = l.OrganisationsID and n.pbName = l.pbName and n.ID > l.ID)
                                          then 0 else 1 end as bit),
            Summary             =   l.pbSummary,
            Listing             =   l.pbListing,
            Description         =   l.pbDescription,
            DownloadPrice       =   isnull(l.pbDownloadPrice, 0),
            ExecutionPrice      =   isnull(l.pbExecutionPrice, 0),
            UpgradePrice        =   isnull(l.pbUpgradePrice, 0),
            Currency            =   isnull(l.pbCurrency, 'GBP'),
            Published           =   l.pbPublished,
            Questions           =   (select count(*) from ACE.PlayBooks_Library_Questions q where q.Playbooks_LibraryID = l.Playbooks_LibraryID),
            Downloads           =   (select count(*) from ACE.Library_Purchases p where p.Playbooks_LibraryID = l.Playbooks_LibraryID
                                     and p.PurchaseType = 'Download' and p.Completed is not null),
            Upgrades            =   (select count(*) from ACE.Library_Purchases p where p.Playbooks_LibraryID = l.Playbooks_LibraryID
                                     and p.PurchaseType = 'Upgrade' and p.Completed is not null),
            Holders             =   (select count(distinct c.OrganisationsID) from ACE.Playbooks_Collection c
                                     where c.Playbooks_LibraryID = l.Playbooks_LibraryID and c.pbRetired is null and c.OrganisationsID <> l.OrganisationsID),
            Executions          =   (select count(*) from ACE.Workbooks w where w.Playbooks_LibraryID = l.Playbooks_LibraryID and w.OrganisationsID <> l.OrganisationsID),
            Revenue             =   isnull((select sum(p.Amount) from ACE.Library_Purchases  p where p.Playbooks_LibraryID = l.Playbooks_LibraryID and p.lpStatus = 'Paid'), 0)
                                  + isnull((select sum(e.Amount) from ACE.Library_Executions e where e.Playbooks_LibraryID = l.Playbooks_LibraryID and e.leStatus = 'Paid'), 0),
            AverageRating       =   (select cast(avg(cast(f.Rating as decimal(4,2))) as decimal(3,1)) from ACE.Library_Feedback f where f.Playbooks_LibraryID = l.Playbooks_LibraryID),
            Ratings             =   (select count(*) from ACE.Library_Feedback f where f.Playbooks_LibraryID = l.Playbooks_LibraryID),
            Recommends          =   (select count(*) from ACE.Library_Feedback f where f.Playbooks_LibraryID = l.Playbooks_LibraryID and f.WouldRecommend = 1),
            Referrals           =   (select count(*) from ACE.Library_Purchases p where p.Playbooks_LibraryID = l.Playbooks_LibraryID
                                     and p.ReferredByOrganisationsID is not null and p.Completed is not null)
from        ACE.Playbooks_Library   l
join        ACE.Organisations       o   on  o.OrganisationsID = l.OrganisationsID
GO

CREATE OR ALTER VIEW ACE.Library_Purchases_View
as
select      PurchaseID = p.ID, p.OrganisationsID, Buyer = b.oName, p.PublisherOrganisationsID, Publisher = s.oName,
            p.Playbooks_LibraryID, Playbook = l.pbName, Version = l.pbVersion, p.PurchaseType, p.Amount, p.Currency,
            Status = p.lpStatus, Description = concat(l.pbName, ' v', l.pbVersion, ' (', s.oName, ')'),
            ReferredBy = r.oName, p.StripeCheckoutID, p.StripePaymentID, p.Playbooks_CollectionID, p.CollectionTitle,
            p.RequestedBy, p.Requested, p.PaidDate, p.Completed, p.Notes
from        ACE.Library_Purchases   p
join        ACE.Playbooks_Library   l   on  l.Playbooks_LibraryID = p.Playbooks_LibraryID
join        ACE.Organisations       b   on  b.OrganisationsID = p.OrganisationsID
join        ACE.Organisations       s   on  s.OrganisationsID = p.PublisherOrganisationsID
left join   ACE.Organisations       r   on  r.OrganisationsID = p.ReferredByOrganisationsID
GO

CREATE OR ALTER VIEW ACE.Library_Executions_View
as
select      ExecutionID = e.ID, e.OrganisationsID, Organisation = b.oName, e.PublisherOrganisationsID, Publisher = s.oName,
            e.Playbooks_LibraryID, Playbook = l.pbName, Version = l.pbVersion, e.Playbooks_CollectionID,
            WorkbookName = json_value(e.WorkbookRequest, '$.WorkbookName'), e.Amount, e.Currency, Status = e.leStatus,
            e.StripeCheckoutID, e.StripePaymentID, e.WorkbooksID, e.RequestedBy, e.Requested, e.PaidDate, e.Completed, e.Notes
from        ACE.Library_Executions  e
join        ACE.Organisations       b   on  b.OrganisationsID = e.OrganisationsID
left join   ACE.Organisations       s   on  s.OrganisationsID = e.PublisherOrganisationsID
left join   ACE.Playbooks_Library   l   on  l.Playbooks_LibraryID = e.Playbooks_LibraryID
GO

CREATE OR ALTER VIEW ACE.Collections_View
as
select      c.OrganisationsID,
            Organisation        =   o.oName,
            c.Playbooks_CollectionID,
            Title               =   coalesce(c.pbTitle, c.pbName),
            PlaybookName        =   c.pbName,
            Version             =   c.pbVersion,
            c.Playbooks_LibraryID,
            Description         =   c.pbDescription,
            Questions           =   ( select count(*) from ACE.PlayBooks_Collection_Questions q where q.Playbooks_CollectionID = c.Playbooks_CollectionID ),
            UnassignedQuestions =   ( select count(*) from ACE.PlayBooks_Collection_Questions q where q.Playbooks_CollectionID = c.Playbooks_CollectionID and q.GroupsID is null ),
            Workbooks           =   ( select count(*) from ACE.Workbooks w where w.PlayBooks_CollectionID = c.Playbooks_CollectionID ),
            c.Created,
            Retired             =   c.pbRetired,
            RetiredReason       =   c.pbRetiredReason,
            ReplacedBy          =   c.pbReplacedByID,
            ChargePerWorkbook   =   ACE.Library_ExecutionPrice(c.Playbooks_CollectionID),
            NewVersionAvailable =   cast(case when exists (select 1 from ACE.Library_Notifications n
                                                           where n.Playbooks_CollectionID = c.Playbooks_CollectionID and n.lnStatus in ('New', 'Read'))
                                          then 1 else 0 end as bit)
from        ACE.Playbooks_Collection    c
join        ACE.Organisations           o   on  o.OrganisationsID = c.OrganisationsID
GO
EXEC sp_refreshview 'ACE.Portal_Collections';
GO

-- portal: the store shows every published playbook; sales figures only on the publisher's own
CREATE OR ALTER VIEW ACE.Portal_Library_Store
as
select      s.Playbooks_LibraryID, s.Publisher, s.Name, s.Version, s.ListingStatus, s.IsLatestVersion, s.Summary, s.Listing,
            s.DownloadPrice, s.ExecutionPrice, s.UpgradePrice, s.Currency, s.Published, s.Questions,
            s.AverageRating, s.Ratings, s.Recommends,
            IsMine              =   cast(case when s.PublisherOrganisationsID = x.OrgID then 1 else 0 end as bit),
            YouHaveIt           =   cast(case when exists (select 1 from ACE.Playbooks_Collection c where c.OrganisationsID = x.OrgID
                                                           and c.Playbooks_LibraryID = s.Playbooks_LibraryID and c.pbRetired is null) then 1 else 0 end as bit),
            YouHaveOlderVersion =   cast(case when exists (select 1 from ACE.Playbooks_Collection c
                                                           join ACE.Playbooks_Library o on o.Playbooks_LibraryID = c.Playbooks_LibraryID
                                                           where c.OrganisationsID = x.OrgID and c.pbRetired is null
                                                           and o.OrganisationsID = s.PublisherOrganisationsID and o.pbName = s.Name
                                                           and o.Playbooks_LibraryID <> s.Playbooks_LibraryID) then 1 else 0 end as bit),
            Downloads           =   case when s.PublisherOrganisationsID = x.OrgID then s.Downloads end,
            Upgrades            =   case when s.PublisherOrganisationsID = x.OrgID then s.Upgrades end,
            Holders             =   case when s.PublisherOrganisationsID = x.OrgID then s.Holders end,
            Executions          =   case when s.PublisherOrganisationsID = x.OrgID then s.Executions end,
            Revenue             =   case when s.PublisherOrganisationsID = x.OrgID then s.Revenue end,
            Referrals           =   case when s.PublisherOrganisationsID = x.OrgID then s.Referrals end
from        ACE.Library_Store_View s
cross join  (select OrgID = cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20))) x
where       x.OrgID is not null
and         (s.ListingStatus = 'Published' or s.PublisherOrganisationsID = x.OrgID)
GO
CREATE OR ALTER VIEW ACE.Portal_Library_Purchases as
select Side = case when OrganisationsID = cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20)) then 'Bought' else 'Sold' end, *
from   ACE.Library_Purchases_View
where  cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20)) in (OrganisationsID, PublisherOrganisationsID)
GO
CREATE OR ALTER VIEW ACE.Portal_Library_Executions as
select Side = case when OrganisationsID = cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20)) then 'Used' else 'Sold' end, *
from   ACE.Library_Executions_View
where  cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20)) in (OrganisationsID, PublisherOrganisationsID)
GO
CREATE OR ALTER VIEW ACE.Portal_Library_Notifications as
select NotificationID = n.ID, n.Playbooks_LibraryID, NewVersion = l.pbVersion, Playbook = l.pbName, n.PreviousLibraryID,
       n.Playbooks_CollectionID, n.Message, Status = n.lnStatus, n.Created, n.ReadBy, n.ReadDate
from   ACE.Library_Notifications n join ACE.Playbooks_Library l on l.Playbooks_LibraryID = n.Playbooks_LibraryID
where  n.OrganisationsID = cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20))
GO
-- reviews are shown without the reviewer's name, except to the publisher and the reviewer
CREATE OR ALTER VIEW ACE.Portal_Library_Reviews as
select f.Playbooks_LibraryID, f.Rating, f.WouldRecommend, f.Comment, f.Given,
       Reviewer = case when l.OrganisationsID = cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20))
                         or f.OrganisationsID = cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20)) then o.oName else 'Verified user' end
from   ACE.Library_Feedback f
join   ACE.Playbooks_Library l on l.Playbooks_LibraryID = f.Playbooks_LibraryID
join   ACE.Organisations     o on o.OrganisationsID = f.OrganisationsID
where  SESSION_CONTEXT(N'ACE.OrgID') is not null
GO

---------------------------------------------------------------------------------------------- the store
CREATE OR ALTER PROCEDURE ACE.Library_Store_Manage (
        @inCmd              varchar(20),            -- BUY | CHECKOUT | PAID | FAILED | CANCEL | EXECUTE | FEEDBACK | NOTIFICATION
                                                    -- SETLISTING | ANNOUNCE
        @inOrg              varchar(81)    = null,  -- BUY / FEEDBACK: the buying organisation (portal: the session's)
        @inLibraryID        varchar(20)    = null,  -- BUY, FEEDBACK, SETLISTING, ANNOUNCE
        @inCollectionID     varchar(20)    = null,  -- EXECUTE
        @inPurchaseID       bigint         = null,  -- CHECKOUT, PAID, FAILED, CANCEL
        @inExecutionID      bigint         = null,  -- CHECKOUT, PAID, FAILED, CANCEL
        @inNotificationID   bigint         = null,  -- NOTIFICATION
        @inTitle            varchar(100)   = null,  -- BUY: title for the new collection
        @inReferredBy       varchar(81)    = null,  -- BUY: organisation that referred the buyer (code, ID or /Name)
        @inWorkbookName     varchar(60)    = null,  -- EXECUTE: workbook details, as for CopyC2W
        @inStartDate        datetime       = null,
        @inDueDate          datetime       = null,
        @inSections         varchar(1000)  = null,
        @inCategories       varchar(1000)  = null,
        @inReferences       varchar(4000)  = null,
        @inExcludeReferences varchar(4000) = null,
        @inExclusionReason  varchar(4000)  = null,
        @inStripeCheckoutID varchar(255)   = null,  -- CHECKOUT
        @inStripePaymentID  varchar(255)   = null,  -- PAID
        @inAmount           decimal(10,2)  = null,  -- PAID: amount received (pounds) - must match
        @inRating           tinyint        = null,  -- FEEDBACK: 1-5
        @inRecommend        bit            = null,  -- FEEDBACK: would recommend
        @inComment          nvarchar(2000) = null,  -- FEEDBACK
        @inStatus           varchar(20)    = null,  -- SETLISTING: Published / Private / Withdrawn;  NOTIFICATION: Read / Dismissed
        @inSummary          varchar(400)   = null,  -- SETLISTING
        @inListing          nvarchar(max)  = null,  -- SETLISTING
        @inDownloadPrice    decimal(10,2)  = null,  -- SETLISTING
        @inExecutionPrice   decimal(10,2)  = null,  -- SETLISTING
        @inUpgradePrice     decimal(10,2)  = null,  -- SETLISTING
        @inBy               varchar(60)    = 'System'
)
as
/*----------  examples
    exec ACE.Library_Store_Manage 'BUY', 'OURC', @inLibraryID = 'TZ...', @inTitle = 'Our charity starter'
    exec ACE.Library_Store_Manage 'CHECKOUT', @inPurchaseID = 1, @inStripeCheckoutID = 'cs_test_...'
    exec ACE.Library_Store_Manage 'PAID', @inPurchaseID = 1, @inStripePaymentID = 'pi_...', @inAmount = 10.00   -- payment service only
    exec ACE.Library_Store_Manage 'EXECUTE', @inCollectionID = 'TZ...', @inWorkbookName = '2027 assessment', @inDueDate = '2027-03-31'
    exec ACE.Library_Store_Manage 'FEEDBACK', 'OURC', @inLibraryID = 'TZ...', @inRating = 5, @inRecommend = 1, @inComment = N'...'
*/
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
---- security check (ACE.Security_Permissions; portal connections only)
if ACE.Session_IsPortal() = 1 and @inOrg is null set @inOrg = cast(SESSION_CONTEXT(N'ACE.OrgID') as nvarchar(20))
declare @SecError varchar(400) = ACE.Session_Check('Library_Store_Manage', @inCmd,
        case when @inCmd in ('SETLISTING', 'ANNOUNCE')     then ACE.Session_OrgOf('Library', @inLibraryID)
             when @inCmd in ('BUY', 'FEEDBACK')            then ACE.Session_OrgOf('Org', @inOrg)
             when @inCmd = 'EXECUTE'                       then ACE.Session_OrgOf('Collection', @inCollectionID)
             when @inCmd = 'NOTIFICATION'                  then ACE.Session_OrgOf('Notification', cast(@inNotificationID as varchar(20)))
             when @inCmd in ('CHECKOUT', 'CANCEL')         then coalesce(ACE.Session_OrgOf('Purchase', cast(@inPurchaseID as varchar(20))),
                                                                         ACE.Session_OrgOf('Execution', cast(@inExecutionID as varchar(20)))) end, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'ACE.UserID') as varchar(60)), @inBy)

set nocount on
set xact_abort on
declare @Org nvarchar(20), @Owner nvarchar(20), @Status varchar(20), @Name varchar(60), @Version varchar(10), @Price decimal(10,2),
        @Currency char(3), @Type varchar(20), @Referrer nvarchar(20), @ID bigint, @Col nvarchar(20), @Lib nvarchar(20),
        @Amount decimal(10,2), @Now datetime = getdate(), @n int

if @inCmd not in ('BUY','CHECKOUT','PAID','FAILED','CANCEL','EXECUTE','FEEDBACK','NOTIFICATION','SETLISTING','ANNOUNCE') BEGIN
    raiserror('Unknown command %s.', 16, 1, @inCmd); return 1;
END

---------------------------------------------------------------------------------------------------------- SETLISTING / ANNOUNCE
if @inCmd in ('SETLISTING', 'ANNOUNCE') BEGIN
    if not exists (select 1 from ACE.Playbooks_Library where Playbooks_LibraryID = @inLibraryID) BEGIN
        raiserror('Library playbook %s not found.', 16, 1, @inLibraryID); return 1;
    END
    if @inCmd = 'SETLISTING' BEGIN
        if @inStatus is not null and @inStatus not in ('Published', 'Private', 'Withdrawn') BEGIN
            raiserror('@inStatus must be Published, Private or Withdrawn.', 16, 1); return 1;
        END
        if @inDownloadPrice < 0 or @inExecutionPrice < 0 or @inUpgradePrice < 0 BEGIN raiserror('Prices cannot be negative.', 16, 1); return 1; END
        update  ACE.Playbooks_Library
        set     pbListingStatus  = coalesce(@inStatus, pbListingStatus),
                pbSummary        = coalesce(@inSummary, pbSummary),
                pbListing        = coalesce(@inListing, pbListing),
                pbDownloadPrice  = coalesce(@inDownloadPrice, pbDownloadPrice),
                pbExecutionPrice = coalesce(@inExecutionPrice, pbExecutionPrice),
                pbUpgradePrice   = coalesce(@inUpgradePrice, pbUpgradePrice),
                pbPublished      = case when @inStatus = 'Published' then coalesce(pbPublished, @Now) else pbPublished end,
                pbPublishedBy    = case when @inStatus = 'Published' then coalesce(pbPublishedBy, @inBy) else pbPublishedBy end,
                Modified = @Now, ModifiedBy = left(@inBy, 20)
        where   Playbooks_LibraryID = @inLibraryID
    END
    if @inCmd = 'ANNOUNCE' or @inStatus = 'Published' exec @n = ACE.Library_NotifyNewVersion @inLibraryID
    select * from ACE.Library_Store_View where Playbooks_LibraryID = @inLibraryID
    return 0
END

---------------------------------------------------------------------------------------------------------- BUY
if @inCmd = 'BUY' BEGIN
    set @Org = ACE.GETOrganisationID('GETID', @inOrg)
    if @Org is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
    select  @Owner = OrganisationsID, @Status = isnull(pbListingStatus, 'Published'), @Name = pbName, @Version = pbVersion,
            @Currency = isnull(pbCurrency, 'GBP')
    from    ACE.Playbooks_Library where Playbooks_LibraryID = @inLibraryID
    if @Owner is null BEGIN raiserror('Library playbook %s not found.', 16, 1, @inLibraryID); return 1; END
    if @Owner = @Org BEGIN raiserror('This is your own playbook - copy it to your collection with CopyL2C.', 16, 1); return 1; END
    if @Status <> 'Published' BEGIN raiserror('That playbook is not available in the store.', 16, 1); return 1; END
    if exists (select 1 from ACE.Playbooks_Collection where OrganisationsID = @Org and Playbooks_LibraryID = @inLibraryID and pbRetired is null) BEGIN
        raiserror('You already have this playbook in your collections.', 16, 1); return 1;
    END

    -- a purchase already waiting for payment is returned rather than duplicated
    select top 1 @ID = ID from ACE.Library_Purchases
    where  OrganisationsID = @Org and Playbooks_LibraryID = @inLibraryID and lpStatus = 'AwaitingPayment' order by ID desc

    if @ID is null BEGIN
        set @Type = case when exists ( select 1 from ACE.Playbooks_Collection c
                                       join   ACE.Playbooks_Library o on o.Playbooks_LibraryID = c.Playbooks_LibraryID
                                       where  c.OrganisationsID = @Org and c.pbRetired is null
                                       and    o.OrganisationsID = @Owner and o.pbName = @Name ) then 'Upgrade' else 'Download' end
        select @Price = case when @Type = 'Upgrade' then isnull(pbUpgradePrice, 0) else isnull(pbDownloadPrice, 0) end
        from   ACE.Playbooks_Library where Playbooks_LibraryID = @inLibraryID
        set @Referrer = nullif(ACE.GETOrganisationID('GETID', @inReferredBy), @Org)

        insert into ACE.Library_Purchases (OrganisationsID, Playbooks_LibraryID, PublisherOrganisationsID, PurchaseType, Amount, Currency,
                                           lpStatus, CollectionTitle, ReferredByOrganisationsID, RequestedBy, Requested)
        values (@Org, @inLibraryID, @Owner, @Type, @Price, @Currency,
                case when @Price = 0 then 'Free' else 'AwaitingPayment' end, nullif(trim(@inTitle), ''), @Referrer, @inBy, @Now)
        set @ID = scope_identity()
        if @Price = 0 exec ACE.Library_CompletePurchase @ID
    END
    select * from ACE.Library_Purchases_View where PurchaseID = @ID
    return 0
END

---------------------------------------------------------------------------------------------------------- EXECUTE
if @inCmd = 'EXECUTE' BEGIN
    declare @Retired datetime, @Replaced nvarchar(20), @Request nvarchar(max)
    select  @Org = c.OrganisationsID, @Lib = c.Playbooks_LibraryID, @Owner = l.OrganisationsID, @Retired = c.pbRetired,
            @Replaced = c.pbReplacedByID, @Currency = isnull(l.pbCurrency, 'GBP')
    from    ACE.Playbooks_Collection c left join ACE.Playbooks_Library l on l.Playbooks_LibraryID = c.Playbooks_LibraryID
    where   c.Playbooks_CollectionID = @inCollectionID
    if @Org is null BEGIN raiserror('Collection %s not found.', 16, 1, @inCollectionID); return 1; END
    if @Retired is not null BEGIN raiserror('That collection has been retired - use its replacement %s.', 16, 1, @Replaced); return 1; END
    if isnull(trim(@inWorkbookName), '') = '' BEGIN raiserror('@inWorkbookName is required.', 16, 1); return 1; END
    if exists (select 1 from ACE.Workbooks where PlayBooks_CollectionID = @inCollectionID and WorkBookName = trim(@inWorkbookName)) BEGIN
        raiserror('There is already a workbook called "%s" for this collection.', 16, 1, @inWorkbookName); return 1;
    END

    set @Price = ACE.Library_ExecutionPrice(@inCollectionID)
    set @Request = (select WorkbookName = trim(@inWorkbookName), StartDate = @inStartDate, DueDate = @inDueDate,
                           Sections = @inSections, Categories = @inCategories, [References] = @inReferences,
                           ExcludeReferences = @inExcludeReferences, ExclusionReason = @inExclusionReason
                    for json path, without_array_wrapper)

    insert into ACE.Library_Executions (OrganisationsID, Playbooks_LibraryID, PublisherOrganisationsID, Playbooks_CollectionID, Amount, Currency,
                                        leStatus, WorkbookRequest, RequestedBy, Requested)
    values (@Org, isnull(@Lib, ''), isnull(@Owner, @Org), @inCollectionID, @Price, @Currency,
            case when @Price = 0 then 'Free' else 'AwaitingPayment' end, @Request, @inBy, @Now)
    set @ID = scope_identity()
    if @Price = 0 exec ACE.Library_CompleteExecution @ID
    select * from ACE.Library_Executions_View where ExecutionID = @ID
    return 0
END

---------------------------------------------------------------------------------------------------------- CHECKOUT / PAID / FAILED / CANCEL
if @inCmd in ('CHECKOUT', 'PAID', 'FAILED', 'CANCEL') BEGIN
    if (@inPurchaseID is null and @inExecutionID is null) or (@inPurchaseID is not null and @inExecutionID is not null) BEGIN
        raiserror('Give either @inPurchaseID or @inExecutionID.', 16, 1); return 1;
    END
    if @inPurchaseID is not null
        select @Status = lpStatus, @Amount = Amount, @Col = Playbooks_CollectionID from ACE.Library_Purchases where ID = @inPurchaseID
    else
        select @Status = leStatus, @Amount = Amount, @Col = WorkbooksID from ACE.Library_Executions where ID = @inExecutionID
    if @Status is null BEGIN raiserror('Payment record not found.', 16, 1); return 1; END

    if @inCmd = 'CHECKOUT' BEGIN
        if @Status <> 'AwaitingPayment' BEGIN raiserror('That is not waiting for payment (it is %s).', 16, 1, @Status); return 1; END
        if isnull(@inStripeCheckoutID, '') = '' BEGIN raiserror('@inStripeCheckoutID is required.', 16, 1); return 1; END
        update ACE.Library_Purchases  set StripeCheckoutID = @inStripeCheckoutID where ID = @inPurchaseID
        update ACE.Library_Executions set StripeCheckoutID = @inStripeCheckoutID where ID = @inExecutionID
    END

    if @inCmd in ('FAILED', 'CANCEL') BEGIN
        if @Status <> 'AwaitingPayment' BEGIN raiserror('That is not waiting for payment (it is %s).', 16, 1, @Status); return 1; END
        set @Status = case @inCmd when 'FAILED' then 'Failed' else 'Cancelled' end
        update ACE.Library_Purchases  set lpStatus = @Status, Notes = concat(@inCmd, ' by ', @inBy) where ID = @inPurchaseID
        update ACE.Library_Executions set leStatus = @Status, Notes = concat(@inCmd, ' by ', @inBy) where ID = @inExecutionID
    END

    if @inCmd = 'PAID' BEGIN
        -- Stripe can send the same event more than once: a completed payment is simply returned again
        if @Status in ('Paid', 'Free') and @Col is not null goto Done
        if @Status not in ('AwaitingPayment', 'Paid') BEGIN raiserror('That is not waiting for payment (it is %s).', 16, 1, @Status); return 1; END
        if @Status = 'AwaitingPayment' BEGIN
            if isnull(@inStripePaymentID, '') = '' BEGIN raiserror('@inStripePaymentID is required.', 16, 1); return 1; END
            if @inAmount is null or @inAmount <> @Amount BEGIN
                declare @Got varchar(20) = cast(@inAmount as varchar(20)), @Due varchar(20) = cast(@Amount as varchar(20))
                raiserror('Amount received (%s) does not match the amount due (%s) - not marked as paid.', 16, 1, @Got, @Due); return 1;
            END
            update ACE.Library_Purchases  set lpStatus = 'Paid', StripePaymentID = @inStripePaymentID, PaidDate = @Now where ID = @inPurchaseID
            update ACE.Library_Executions set leStatus = 'Paid', StripePaymentID = @inStripePaymentID, PaidDate = @Now where ID = @inExecutionID
        END
        -- paid: make the copy / the workbook (a failure here can be retried by sending PAID again)
        if @inPurchaseID  is not null exec ACE.Library_CompletePurchase  @inPurchaseID
        if @inExecutionID is not null exec ACE.Library_CompleteExecution @inExecutionID
    END
Done:
    if @inPurchaseID is not null select * from ACE.Library_Purchases_View  where PurchaseID  = @inPurchaseID
    else                         select * from ACE.Library_Executions_View where ExecutionID = @inExecutionID
    return 0
END

---------------------------------------------------------------------------------------------------------- FEEDBACK
if @inCmd = 'FEEDBACK' BEGIN
    set @Org = ACE.GETOrganisationID('GETID', @inOrg)
    if @Org is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
    if @inRating is null or @inRating not between 1 and 5 BEGIN raiserror('@inRating must be 1 to 5.', 16, 1); return 1; END
    if not exists (select 1 from ACE.Playbooks_Collection where OrganisationsID = @Org and Playbooks_LibraryID = @inLibraryID)
       or exists (select 1 from ACE.Playbooks_Library where Playbooks_LibraryID = @inLibraryID and OrganisationsID = @Org) BEGIN
        raiserror('Only organisations that have used this playbook can give feedback on it.', 16, 1); return 1;
    END
    update ACE.Library_Feedback set Rating = @inRating, WouldRecommend = @inRecommend, Comment = @inComment, GivenBy = @inBy, Modified = @Now
    where  OrganisationsID = @Org and Playbooks_LibraryID = @inLibraryID
    if @@rowcount = 0
        insert into ACE.Library_Feedback (OrganisationsID, Playbooks_LibraryID, Rating, WouldRecommend, Comment, GivenBy, Given)
        values (@Org, @inLibraryID, @inRating, @inRecommend, @inComment, @inBy, @Now)
    select Playbooks_LibraryID, AverageRating, Ratings, Recommends from ACE.Library_Store_View where Playbooks_LibraryID = @inLibraryID
    return 0
END

---------------------------------------------------------------------------------------------------------- NOTIFICATION
if @inCmd = 'NOTIFICATION' BEGIN
    if isnull(@inStatus, 'Read') not in ('Read', 'Dismissed') BEGIN raiserror('@inStatus must be Read or Dismissed.', 16, 1); return 1; END
    update ACE.Library_Notifications set lnStatus = isnull(@inStatus, 'Read'), ReadBy = @inBy, ReadDate = @Now
    where  ID = @inNotificationID and lnStatus in ('New', 'Read')
    if @@rowcount = 0 BEGIN raiserror('Notification not found, or already actioned.', 16, 1); return 1; END
    return 0
END
return 0
GO

---------------------------------------------------------------------------------------------- permissions
MERGE ACE.Security_Permissions AS t
USING (VALUES ('Library_Publish',       '*',            'OrgAdmin', 'publish a collection to the library store'),
              ('Library_Store_Manage',  'BUY',          'OrgAdmin', 'buy / upgrade a playbook (spends money)'),
              ('Library_Store_Manage',  'CHECKOUT',     'OrgAdmin', 'record the Stripe checkout session'),
              ('Library_Store_Manage',  'CANCEL',       'OrgAdmin', 'cancel an unpaid purchase or use'),
              ('Library_Store_Manage',  'EXECUTE',      'OrgAdmin', 'start a (possibly charged) workbook'),
              ('Library_Store_Manage',  'SETLISTING',   'OrgAdmin', 'publisher: listing text, prices, status'),
              ('Library_Store_Manage',  'ANNOUNCE',     'OrgAdmin', 'publisher: notify holders of older versions'),
              ('Library_Store_Manage',  'FEEDBACK',     'Write',    'rate and review a playbook you have used'),
              ('Library_Store_Manage',  'NOTIFICATION', 'Any',      'mark a notification read / dismissed'),
              ('Library_Store_Manage',  'PAID',         'Deny',     'payment service only (Stripe webhook), not the portal'),
              ('Library_Store_Manage',  'FAILED',       'Deny',     'payment service only (Stripe webhook), not the portal'),
              ('Library_CompletePurchase',  '*',        'Deny',     'internal'),
              ('Library_CompleteExecution', '*',        'Deny',     'internal'),
              ('Library_NotifyNewVersion',  '*',        'Deny',     'internal')) AS s (ProcName, Command, Requirement, Notes)
ON    t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'Setup');
GO

---------------------------------------------------------------------------------------------- store check in the catalog procedure
DECLARE @def nvarchar(max) = OBJECT_DEFINITION(OBJECT_ID('ACE.Playbooks_Library_Catalog_Manage')), @pos int, @hdr int;
IF @def NOT LIKE '%---- library store check%' BEGIN
    SET @hdr = PATINDEX('%create%procedure%', @def);
    SET @pos = CHARINDEX('set nocount on', @def, CHARINDEX('procedure', @def, @hdr));
    IF @pos = 0 RAISERROR('No "set nocount on" in the catalog procedure - cannot add the store check.', 16, 1);
    SET @def = STUFF(@def, @pos, 0, N'---- library store check (priced / unpublished playbooks, retired collections)
declare @StoreError varchar(400) = case when @inCmd in (''CopyL2C'', ''CopyC2W'') then ACE.Library_StoreCheck(@inCmd, @inParm1, @inParm2) end
if @StoreError is not null BEGIN raiserror(''%s'', 16, 1, @StoreError); return 1; END
');
    SET @pos = CHARINDEX('procedure', @def, @hdr);
    SET @def = LEFT(@def, @hdr - 1) + N'CREATE OR ALTER PROCEDURE' + SUBSTRING(@def, @pos + 9, LEN(@def));
    EXEC sp_executesql @def;
    PRINT 'Store check added to Playbooks_Library_Catalog_Manage.';
END
GO
