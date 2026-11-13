/*  11_Playbook_copy_manage.sql  (shared, {[SchemaName]} template - playbook engine v2)

    Playbook_VersionChain(id)   every version of a playbook (it, the ones before it and the ones after it)
    Playbook_CopyContent        internal: copies sections, questions, answers, categories, RACI, conditions and report links
                                from one playbook to another, matched by their keys (SectionKey, QuestionKey, OptionKey), so
                                rows already in the target are left alone
    Playbook_CopyInternal       internal: a new playbook row + its content
    Playbook_Manage             the playbook life cycle:
        DOWNLOAD    library -> the organisation's collection (records the library entry as OriginPlaybooksID)
        COPY        collection -> collection, with a new name (e.g. Playbook for quick checks)
        NEWVERSION  a draft copy of a locked playbook, to change it (PreviousVersionID)
        RELEASE     a draft becomes Published; the version it replaces becomes Superseded
        RETIRE      no longer used
        PUBLISH     collection -> library; only the organisation's own playbooks (not from the library); owned by the
                    library owner, with the organisation as publisher; a later publish is a new library version
        UPGRADE     a downloaded playbook moves to the library's newer version as a new draft version, keeping the
                    organisation's changes (include / exclude, overrides, notes, its own sections and questions)
*/
CREATE OR ALTER FUNCTION {[SchemaName]}.Playbook_VersionChain (@inPlaybooksID nvarchar(20))
RETURNS @Chain TABLE (PlaybooksID nvarchar(20) PRIMARY KEY, Steps int)
AS
--[1.0  12/11/26  Rab / Claude
BEGIN
    DECLARE @Root nvarchar(20) = @inPlaybooksID, @Prev nvarchar(20), @n int = 0;
    WHILE @n < 100 BEGIN
        SELECT @Prev = PreviousVersionID FROM {[SchemaName]}.Playbooks WHERE PlaybooksID = @Root;
        IF @Prev IS NULL BREAK;
        SELECT @Root = @Prev, @Prev = NULL, @n += 1;
    END
    INSERT @Chain VALUES (@Root, 0);
    SET @n = 0;
    WHILE @@ROWCOUNT > 0 AND @n < 100 BEGIN
        SET @n += 1;
        INSERT @Chain SELECT p.PlaybooksID, @n FROM {[SchemaName]}.Playbooks p
        JOIN @Chain c ON c.PlaybooksID = p.PreviousVersionID WHERE c.Steps = @n - 1 AND p.PlaybooksID NOT IN (SELECT PlaybooksID FROM @Chain);
    END
    RETURN;
END
GO

---------------------------------------------------------------------------------------------- Playbook_CopyContent
CREATE OR ALTER PROCEDURE {[SchemaName]}.Playbook_CopyContent (
        @inFromID       nvarchar(20),
        @inToID         nvarchar(20),
        @inOnlyLocal    bit           = 0,      -- 1: only the source's own (IsLocal) rows - an upgrade carrying them over
        @inBy           varchar(60)   = 'System'
)
as
--[Purpose : internal (no portal permission): copy a playbook's content into another, matched by key
--[1.0              12/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Org nvarchar(20) = (select OrganisationsID from {[SchemaName]}.Playbooks where PlaybooksID = @inToID),
        @Active nvarchar(20) = {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @Now datetime = getdate()
declare @NewQ table (QuestionKey varchar(40) primary key)

-- sections
insert into {[SchemaName]}.Playbooks_Sections (StatusID, OrganisationsID, PlaybooksID, SectionKey, Code, Name, Description, SortOrder, Weighting,
                                               IsIncluded, ExclusionReason, IsLocal, Notes, Created, CreatedBy)
select  @Active, @Org, @inToID, s.SectionKey, s.Code, s.Name, s.Description, s.SortOrder, s.Weighting, s.IsIncluded, s.ExclusionReason,
        @inOnlyLocal, s.Notes, @Now, @inBy
from    {[SchemaName]}.Playbooks_Sections s
where   s.PlaybooksID = @inFromID and (@inOnlyLocal = 0 or s.IsLocal = 1)
and     not exists (select 1 from {[SchemaName]}.Playbooks_Sections t where t.PlaybooksID = @inToID and t.SectionKey = s.SectionKey)
order   by s.SortOrder
update  t set ParentSectionsID = tp.Playbooks_SectionsID
from    {[SchemaName]}.Playbooks_Sections t
join    {[SchemaName]}.Playbooks_Sections s  on s.PlaybooksID = @inFromID and s.SectionKey = t.SectionKey
join    {[SchemaName]}.Playbooks_Sections sp on sp.Playbooks_SectionsID = s.ParentSectionsID
join    {[SchemaName]}.Playbooks_Sections tp on tp.PlaybooksID = @inToID and tp.SectionKey = sp.SectionKey
where   t.PlaybooksID = @inToID and t.ParentSectionsID is null

-- questions
insert into {[SchemaName]}.Playbooks_Questions (StatusID, OrganisationsID, PlaybooksID, Playbooks_SectionsID, SortOrder, QuestionKey, Reference, Code, Title,
                                                Question, QuestionPlain, Guidance, AnswerTypeID, Unit, DirectionID, PassValue, WarnValue, MinValue, MaxValue,
                                                Weighting, MaxScore, PassScore, AllowNA, CommentRequired, EvidenceRequired, ImpactID, RiskStatement,
                                                DefaultGroupName, IsIncluded, ExclusionReason, InclusionBasis, InclusionJustification, IsLocal, Notes, Created, CreatedBy)
output  inserted.QuestionKey into @NewQ
select  @Active, @Org, @inToID, ts.Playbooks_SectionsID, q.SortOrder, q.QuestionKey, q.Reference, q.Code, q.Title, q.Question, q.QuestionPlain, q.Guidance,
        q.AnswerTypeID, q.Unit, q.DirectionID, q.PassValue, q.WarnValue, q.MinValue, q.MaxValue, q.Weighting, q.MaxScore, q.PassScore, q.AllowNA,
        q.CommentRequired, q.EvidenceRequired, q.ImpactID, q.RiskStatement, q.DefaultGroupName, q.IsIncluded, q.ExclusionReason, q.InclusionBasis,
        q.InclusionJustification, @inOnlyLocal, q.Notes, @Now, @inBy
from    {[SchemaName]}.Playbooks_Questions q
left join {[SchemaName]}.Playbooks_Sections ss on ss.Playbooks_SectionsID = q.Playbooks_SectionsID
left join {[SchemaName]}.Playbooks_Sections ts on ts.PlaybooksID = @inToID and ts.SectionKey = ss.SectionKey
where   q.PlaybooksID = @inFromID and (@inOnlyLocal = 0 or q.IsLocal = 1)
and     not exists (select 1 from {[SchemaName]}.Playbooks_Questions t where t.PlaybooksID = @inToID and t.QuestionKey = q.QuestionKey)
order   by q.SortOrder
update  t set ParentQuestionsID = tp.Playbooks_QuestionsID
from    {[SchemaName]}.Playbooks_Questions t
join    {[SchemaName]}.Playbooks_Questions s  on s.PlaybooksID = @inFromID and s.QuestionKey = t.QuestionKey
join    {[SchemaName]}.Playbooks_Questions sp on sp.Playbooks_QuestionsID = s.ParentQuestionsID
join    {[SchemaName]}.Playbooks_Questions tp on tp.PlaybooksID = @inToID and tp.QuestionKey = sp.QuestionKey
where   t.PlaybooksID = @inToID and t.ParentQuestionsID is null

-- answers: all of a new question's, and (upgrade) the source's own answers on questions already there
insert into {[SchemaName]}.Playbooks_Answer_Options (StatusID, OrganisationsID, Playbooks_QuestionsID, OptionKey, DimensionID, SortOrder, AnswerText, AnswerValue,
                                                     KeywordsID, Score, RiskLevelID, RequiresComment, RequiresEvidence, IsFailCondition, TriggersAction,
                                                     IsIncluded, IsLocal, Notes, Created, CreatedBy)
select  @Active, @Org, tq.Playbooks_QuestionsID, o.OptionKey, o.DimensionID, o.SortOrder, o.AnswerText, o.AnswerValue, o.KeywordsID, o.Score, o.RiskLevelID,
        o.RequiresComment, o.RequiresEvidence, o.IsFailCondition, o.TriggersAction, o.IsIncluded,
        case when @inOnlyLocal = 1 then 1 else 0 end, o.Notes, @Now, @inBy
from    {[SchemaName]}.Playbooks_Answer_Options o
join    {[SchemaName]}.Playbooks_Questions sq on sq.Playbooks_QuestionsID = o.Playbooks_QuestionsID and sq.PlaybooksID = @inFromID
join    {[SchemaName]}.Playbooks_Questions tq on tq.PlaybooksID = @inToID and tq.QuestionKey = sq.QuestionKey
where   (sq.QuestionKey in (select QuestionKey from @NewQ) or (@inOnlyLocal = 1 and o.IsLocal = 1))
and     not exists (select 1 from {[SchemaName]}.Playbooks_Answer_Options t where t.Playbooks_QuestionsID = tq.Playbooks_QuestionsID and t.OptionKey = o.OptionKey)

-- a new question's categories, RACI, report links and conditions
insert into {[SchemaName]}.Playbooks_Question_Categories (StatusID, OrganisationsID, Playbooks_QuestionsID, CategoryName, Notes, Created, CreatedBy)
select  @Active, @Org, tq.Playbooks_QuestionsID, c.CategoryName, c.Notes, @Now, @inBy
from    {[SchemaName]}.Playbooks_Question_Categories c
join    {[SchemaName]}.Playbooks_Questions sq on sq.Playbooks_QuestionsID = c.Playbooks_QuestionsID and sq.PlaybooksID = @inFromID
join    {[SchemaName]}.Playbooks_Questions tq on tq.PlaybooksID = @inToID and tq.QuestionKey = sq.QuestionKey
where   sq.QuestionKey in (select QuestionKey from @NewQ)

insert into {[SchemaName]}.Playbooks_Question_RACI (StatusID, OrganisationsID, Playbooks_QuestionsID, RACIID, GroupName, GroupsID, RoleName, UsersID, IsRequired, Notes, Created, CreatedBy)
select  @Active, @Org, tq.Playbooks_QuestionsID, r.RACIID, r.GroupName, case when r.OrganisationsID = @Org then r.GroupsID end, r.RoleName,
        case when r.OrganisationsID = @Org then r.UsersID end, r.IsRequired, r.Notes, @Now, @inBy
from    {[SchemaName]}.Playbooks_Question_RACI r
join    {[SchemaName]}.Playbooks_Questions sq on sq.Playbooks_QuestionsID = r.Playbooks_QuestionsID and sq.PlaybooksID = @inFromID
join    {[SchemaName]}.Playbooks_Questions tq on tq.PlaybooksID = @inToID and tq.QuestionKey = sq.QuestionKey
where   sq.QuestionKey in (select QuestionKey from @NewQ)

insert into {[SchemaName]}.Playbooks_Question_Reports (StatusID, OrganisationsID, Playbooks_QuestionsID, ReportsID, IsRequired, Purpose, SortOrder, Notes, Created, CreatedBy)
select  @Active, @Org, tq.Playbooks_QuestionsID, r.ReportsID, r.IsRequired, r.Purpose, r.SortOrder, r.Notes, @Now, @inBy
from    {[SchemaName]}.Playbooks_Question_Reports r
join    {[SchemaName]}.Playbooks_Questions sq on sq.Playbooks_QuestionsID = r.Playbooks_QuestionsID and sq.PlaybooksID = @inFromID
join    {[SchemaName]}.Playbooks_Questions tq on tq.PlaybooksID = @inToID and tq.QuestionKey = sq.QuestionKey
where   sq.QuestionKey in (select QuestionKey from @NewQ)

insert into {[SchemaName]}.Playbooks_Question_Conditions (StatusID, OrganisationsID, Playbooks_QuestionsID, DependsOnQuestionsID, OperatorID,
                                                          Playbooks_Answer_OptionsID, Value, ActionID, Notes, Created, CreatedBy)
select  @Active, @Org, tq.Playbooks_QuestionsID, td.Playbooks_QuestionsID, c.OperatorID, tao.Playbooks_Answer_OptionsID, c.Value, c.ActionID, c.Notes, @Now, @inBy
from    {[SchemaName]}.Playbooks_Question_Conditions c
join    {[SchemaName]}.Playbooks_Questions sq on sq.Playbooks_QuestionsID = c.Playbooks_QuestionsID and sq.PlaybooksID = @inFromID
join    {[SchemaName]}.Playbooks_Questions tq on tq.PlaybooksID = @inToID and tq.QuestionKey = sq.QuestionKey
join    {[SchemaName]}.Playbooks_Questions sd on sd.Playbooks_QuestionsID = c.DependsOnQuestionsID
join    {[SchemaName]}.Playbooks_Questions td on td.PlaybooksID = @inToID and td.QuestionKey = sd.QuestionKey
left join {[SchemaName]}.Playbooks_Answer_Options sao on sao.Playbooks_Answer_OptionsID = c.Playbooks_Answer_OptionsID
left join {[SchemaName]}.Playbooks_Answer_Options tao on tao.Playbooks_QuestionsID = td.Playbooks_QuestionsID and tao.OptionKey = sao.OptionKey
where   sq.QuestionKey in (select QuestionKey from @NewQ)
return 0
GO

---------------------------------------------------------------------------------------------- Playbook_CopyInternal
CREATE OR ALTER PROCEDURE {[SchemaName]}.Playbook_CopyInternal (
        @inSourceID             nvarchar(20),
        @inOrg                  nvarchar(20),
        @inKind                 varchar(20),            -- Library | Collection
        @inState                varchar(20)  = 'Draft',
        @inName                 varchar(200) = null,    -- default: the source's
        @inTitle                varchar(200) = null,
        @inVersion              varchar(20)  = null,    -- default: the source's
        @inPreviousID           nvarchar(20) = null,
        @inSourcePlaybooksID    nvarchar(20) = null,
        @inOriginID             nvarchar(20) = null,
        @inPublisherOrg         nvarchar(20) = null,
        @inPublisherName        varchar(200) = null,
        @inPublishedFromID      nvarchar(20) = null,
        @inBy                   varchar(60)  = 'System',
        @outNewID               nvarchar(20) = null output
)
as
--[Purpose : internal (no portal permission): a new playbook row copied from another, with all its content
--[1.0              12/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Row bigint
BEGIN TRY BEGIN TRAN
    insert into {[SchemaName]}.Playbooks (StatusID, OrganisationsID, KindID, Name, Title, Description, StandardName, StandardVersion, Version, StateID,
                                          PreviousVersionID, SourcePlaybooksID, OriginPlaybooksID, PublisherOrganisationsID, PublisherName,
                                          PublishedFromPlaybooksID, ValidFrom, ValidTo, Notes, Created, CreatedBy)
    select  {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @inOrg, {[SchemaName]}.KW('PlaybookKind', @inKind),
            isnull(@inName, p.Name), @inTitle, p.Description, p.StandardName, p.StandardVersion, isnull(@inVersion, p.Version),
            {[SchemaName]}.KW('PlaybookState', @inState), @inPreviousID, @inSourcePlaybooksID, @inOriginID,
            @inPublisherOrg, @inPublisherName, @inPublishedFromID, p.ValidFrom, p.ValidTo, p.Notes, getdate(), @inBy
    from    {[SchemaName]}.Playbooks p where p.PlaybooksID = @inSourceID
    set @Row = scope_identity()
    if @Row is null raiserror('Playbook %s not found.', 16, 1, @inSourceID)
    select @outNewID = PlaybooksID from {[SchemaName]}.Playbooks where ID = @Row
    exec {[SchemaName]}.Playbook_CopyContent @inSourceID, @outNewID, 0, @inBy
COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH
return 0
GO

---------------------------------------------------------------------------------------------- Playbook_Manage
CREATE OR ALTER PROCEDURE {[SchemaName]}.Playbook_Manage (
        @inCmd              varchar(20),            -- DOWNLOAD | COPY | NEWVERSION | RELEASE | RETIRE | PUBLISH | UPGRADE
        @inPlaybookID       nvarchar(20),
        @inTitle            varchar(200)  = null,   -- DOWNLOAD / COPY: the collection playbook's name
        @inOrg              varchar(81)   = null,   -- DOWNLOAD outside the portal: the organisation (code, ID or /Name)
        @inSummary          varchar(400)  = null,   -- PUBLISH: the store's one-line summary
        @inListing          nvarchar(max) = null,   -- PUBLISH: the store page
        @inPublisherName    varchar(200)  = null,   -- PUBLISH: shown as publisher (default: the organisation's name)
        @inBy               varchar(60)   = 'System'
)
as
--[Purpose : the playbook life cycle - see the header of 11_Playbook_copy_manage.sql
--[1.0              12/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Kind varchar(20), @State varchar(20), @POrg nvarchar(20), @Org nvarchar(20), @Name varchar(200), @Title varchar(200), @Version varchar(20),
        @Source nvarchar(20), @Origin nvarchar(20), @PubOrg nvarchar(20), @PubName varchar(200), @New nvarchar(20), @Latest nvarchar(20),
        @SecError varchar(400), @Now datetime = getdate()

select  @Kind = {[SchemaName]}.KWName(KindID), @State = {[SchemaName]}.KWName(StateID), @POrg = OrganisationsID, @Name = Name, @Title = Title,
        @Version = Version, @Source = SourcePlaybooksID, @Origin = OriginPlaybooksID, @PubOrg = PublisherOrganisationsID, @PubName = PublisherName
from    {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
if @Kind is null BEGIN raiserror('Playbook %s not found.', 16, 1, @inPlaybookID); return 1; END
if @inCmd not in ('DOWNLOAD','COPY','NEWVERSION','RELEASE','RETIRE','PUBLISH','UPGRADE') BEGIN
    raiserror('Unknown command %s - use DOWNLOAD, COPY, NEWVERSION, RELEASE, RETIRE, PUBLISH or UPGRADE.', 16, 1, @inCmd); return 1;
END

-- the organisation acting: the session's (portal), else @inOrg (DOWNLOAD) or the playbook's
set @Org = case when {[SchemaName]}.Session_IsPortal() = 1 then cast(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') as nvarchar(20))
                when @inCmd = 'DOWNLOAD' then {[SchemaName]}.GETOrganisationID('GETID', @inOrg) else @POrg end
set @SecError = {[SchemaName]}.Session_Check('Playbook_Manage', @inCmd, case when @inCmd = 'DOWNLOAD' then @Org else @POrg end, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
if @Org is null BEGIN throw 50000, N'Organisation not found.', 1; return 1; END

---------------------------------------------------------------------------------------------- DOWNLOAD
if @inCmd = 'DOWNLOAD' BEGIN
    if @Kind <> 'Library' BEGIN throw 50000, N'Only a library playbook can be downloaded.', 1; return 1; END
    if @State <> 'Published' BEGIN raiserror('That playbook is not available (%s).', 16, 1, @State); return 1; END
    if exists (select 1 from {[SchemaName]}.Playbooks_Listing where PlaybooksID = @inPlaybookID
               and (DownloadPrice > 0 or {[SchemaName]}.KWName(ListingStatusID) <> 'Published')) BEGIN
        throw 50000, N'That playbook is not free to download from the store yet.', 1; return 1;
    END
    if exists (select 1 from {[SchemaName]}.Playbooks c join {[SchemaName]}.Playbook_VersionChain(@inPlaybookID) v on v.PlaybooksID = c.OriginPlaybooksID
               where c.OrganisationsID = @Org and {[SchemaName]}.KWName(c.StateID) not in ('Superseded', 'Retired')) BEGIN
        throw 50000, N'That playbook is already in your collection. Copy it there to make another version of it, or upgrade it.', 1; return 1;
    END
    exec {[SchemaName]}.Playbook_CopyInternal @inPlaybookID, @Org, 'Collection', 'Published', @Name, @inTitle, @Version, null,
         @inPlaybookID, @inPlaybookID, @PubOrg, @PubName, null, @inBy, @New output
END

---------------------------------------------------------------------------------------------- COPY
if @inCmd = 'COPY' BEGIN
    if @Kind <> 'Collection' BEGIN throw 50000, N'Copy a playbook from your collection (download a library playbook first).', 1; return 1; END
    if nullif(trim(@inTitle), '') is null BEGIN throw 50000, N'Give the copy a name.', 1; return 1; END
    if exists (select 1 from {[SchemaName]}.Playbooks where OrganisationsID = @POrg and coalesce(Title, Name) = trim(@inTitle)
               and {[SchemaName]}.KWName(StateID) not in ('Superseded', 'Retired')) BEGIN
        raiserror('There is already a playbook called "%s" in your collection.', 16, 1, @inTitle); return 1;
    END
    exec {[SchemaName]}.Playbook_CopyInternal @inPlaybookID, @POrg, 'Collection', 'Draft', @Name, @inTitle, '1.0', null,
         @inPlaybookID, @Origin, @PubOrg, @PubName, null, @inBy, @New output
    -- the copy is the organisation's own playbook: everything in it counts as from its source
END

---------------------------------------------------------------------------------------------- NEWVERSION
if @inCmd = 'NEWVERSION' BEGIN
    if @State in ('Superseded', 'Retired') BEGIN raiserror('That version is %s; use the latest version.', 16, 1, @State); return 1; END
    if exists (select 1 from {[SchemaName]}.Playbooks where PreviousVersionID = @inPlaybookID) BEGIN
        throw 50000, N'There is already a newer version of this playbook.', 1; return 1;
    END
    if {[SchemaName]}.Playbook_IsLocked(@inPlaybookID) = 0 BEGIN
        throw 50000, N'This playbook is not in use yet, so it can be changed as it is.', 1; return 1;
    END
    declare @Next varchar(20) = coalesce(format(try_cast(@Version as decimal(9,1)) + 0.1, '0.0'), @Version + '.1')
    exec {[SchemaName]}.Playbook_CopyInternal @inPlaybookID, @POrg, @Kind, 'Draft', @Name, @Title, @Next, @inPlaybookID,
         @Source, @Origin, @PubOrg, @PubName, null, @inBy, @New output
    -- the new version carries the same keys, and the same "own" flags
    update n set IsLocal = o.IsLocal from {[SchemaName]}.Playbooks_Sections n
    join {[SchemaName]}.Playbooks_Sections o on o.PlaybooksID = @inPlaybookID and o.SectionKey = n.SectionKey where n.PlaybooksID = @New
    update n set IsLocal = o.IsLocal from {[SchemaName]}.Playbooks_Questions n
    join {[SchemaName]}.Playbooks_Questions o on o.PlaybooksID = @inPlaybookID and o.QuestionKey = n.QuestionKey where n.PlaybooksID = @New
    update n set IsLocal = o.IsLocal from {[SchemaName]}.Playbooks_Answer_Options n
    join {[SchemaName]}.Playbooks_Questions nq on nq.Playbooks_QuestionsID = n.Playbooks_QuestionsID and nq.PlaybooksID = @New
    join {[SchemaName]}.Playbooks_Questions oq on oq.PlaybooksID = @inPlaybookID and oq.QuestionKey = nq.QuestionKey
    join {[SchemaName]}.Playbooks_Answer_Options o on o.Playbooks_QuestionsID = oq.Playbooks_QuestionsID and o.OptionKey = n.OptionKey
    if @Kind = 'Library'
        insert into {[SchemaName]}.Playbooks_Listing (StatusID, OrganisationsID, PlaybooksID, ListingStatusID, Summary, Listing, DownloadPrice, ExecutionPrice,
                                                      UpgradePrice, Currency, Created, CreatedBy)
        select StatusID, OrganisationsID, @New, ListingStatusID, Summary, Listing, DownloadPrice, ExecutionPrice, UpgradePrice, Currency, @Now, @inBy
        from   {[SchemaName]}.Playbooks_Listing where PlaybooksID = @inPlaybookID
END

---------------------------------------------------------------------------------------------- RELEASE / RETIRE
if @inCmd = 'RELEASE' BEGIN
    if @State <> 'Draft' BEGIN raiserror('Only a draft can be released (this one is %s).', 16, 1, @State); return 1; END
    BEGIN TRY BEGIN TRAN
        update {[SchemaName]}.Playbooks set StateID = {[SchemaName]}.KW('PlaybookState', 'Published'), Modified = @Now, ModifiedBy = @inBy
        where  PlaybooksID = @inPlaybookID
        update p set StateID = {[SchemaName]}.KW('PlaybookState', 'Superseded'), Modified = @Now, ModifiedBy = @inBy
        from   {[SchemaName]}.Playbooks p join {[SchemaName]}.Playbooks n on n.PreviousVersionID = p.PlaybooksID
        where  n.PlaybooksID = @inPlaybookID
        update {[SchemaName]}.Playbooks_Listing set Published = isnull(Published, @Now), PublishedBy = isnull(PublishedBy, @inBy)
        where  PlaybooksID = @inPlaybookID
    COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH
    set @New = @inPlaybookID
END
if @inCmd = 'RETIRE' BEGIN
    update {[SchemaName]}.Playbooks set StateID = {[SchemaName]}.KW('PlaybookState', 'Retired'), Modified = @Now, ModifiedBy = @inBy
    where  PlaybooksID = @inPlaybookID
    set @New = @inPlaybookID
END

---------------------------------------------------------------------------------------------- PUBLISH
if @inCmd = 'PUBLISH' BEGIN
    if @Kind <> 'Collection' BEGIN throw 50000, N'Publish a playbook from your collection.', 1; return 1; END
    if @Origin is not null BEGIN throw 50000, N'This playbook came from the library, so it cannot be published again (even if changed).', 1; return 1; END
    if @State in ('Superseded', 'Retired') BEGIN throw 50000, N'Publish the latest version of this playbook.', 1; return 1; END
    declare @Owner nvarchar(20) = {[SchemaName]}.Library_OwnerID()
    if @Owner is null BEGIN throw 50000, N'The library owner is not set (System setting Library / Owner).', 1; return 1; END
    -- an earlier publish of this playbook (any of its versions): the new library entry is its next version
    select top 1 @Latest = l.PlaybooksID from {[SchemaName]}.Playbooks l
    where  l.PublishedFromPlaybooksID in (select PlaybooksID from {[SchemaName]}.Playbook_VersionChain(@inPlaybookID))
    and    l.PlaybooksID not in (select PreviousVersionID from {[SchemaName]}.Playbooks where PreviousVersionID is not null)
    order  by l.ID desc
    if exists (select 1 from {[SchemaName]}.Playbooks where PublishedFromPlaybooksID = @inPlaybookID) BEGIN
        throw 50000, N'This version is already in the library; make a new version to publish changes.', 1; return 1;
    END
    set @PubName = coalesce(nullif(trim(@inPublisherName), ''), (select oName from {[SchemaName]}.Organisations where OrganisationsID = @POrg))
    BEGIN TRY BEGIN TRAN
        exec {[SchemaName]}.Playbook_CopyInternal @inPlaybookID, @Owner, 'Library', 'Published', @Name, null, @Version, @Latest,
             @inPlaybookID, null, @POrg, @PubName, @inPlaybookID, @inBy, @New output
        insert into {[SchemaName]}.Playbooks_Listing (StatusID, OrganisationsID, PlaybooksID, ListingStatusID, Summary, Listing, Published, PublishedBy, Created, CreatedBy)
        select {[SchemaName]}.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), @Owner, @New, {[SchemaName]}.KW('ListingStatus', 'Published'),
               coalesce(@inSummary, (select Summary from {[SchemaName]}.Playbooks_Listing where PlaybooksID = @Latest)),
               coalesce(@inListing, (select Listing from {[SchemaName]}.Playbooks_Listing where PlaybooksID = @Latest)), @Now, @inBy, @Now, @inBy
        if @Latest is not null
            update {[SchemaName]}.Playbooks set StateID = {[SchemaName]}.KW('PlaybookState', 'Superseded'), Modified = @Now, ModifiedBy = @inBy
            where  PlaybooksID = @Latest
        -- the published collection playbook is now in use
        update {[SchemaName]}.Playbooks set StateID = {[SchemaName]}.KW('PlaybookState', 'Published'), Modified = @Now, ModifiedBy = @inBy
        where  PlaybooksID = @inPlaybookID and {[SchemaName]}.KWName(StateID) = 'Draft'
    COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH
END

---------------------------------------------------------------------------------------------- UPGRADE
if @inCmd = 'UPGRADE' BEGIN
    if @Kind <> 'Collection' or @Source is null BEGIN throw 50000, N'Only a playbook copied from another can be upgraded.', 1; return 1; END
    if exists (select 1 from {[SchemaName]}.Playbooks where PreviousVersionID = @inPlaybookID) BEGIN
        throw 50000, N'There is already a newer version of this playbook in your collection.', 1; return 1;
    END
    -- the newest released version after the one it was copied from
    declare @Chain table (PlaybooksID nvarchar(20) primary key, Steps int)
    insert @Chain select PlaybooksID, Steps from {[SchemaName]}.Playbook_VersionChain(@Source)
    select top 1 @Latest = p.PlaybooksID from {[SchemaName]}.Playbooks p join @Chain v on v.PlaybooksID = p.PlaybooksID
    where  {[SchemaName]}.KWName(p.StateID) = 'Published' and v.Steps > (select Steps from @Chain where PlaybooksID = @Source)
    order  by v.Steps desc
    if @Latest is null or @Latest = @Source BEGIN throw 50000, N'This playbook is already on the latest version of its source.', 1; return 1; END

    declare @LName varchar(200), @LVersion varchar(20), @LPubOrg nvarchar(20), @LPubName varchar(200)
    select  @LName = Name, @LVersion = Version, @LPubOrg = PublisherOrganisationsID, @LPubName = PublisherName from {[SchemaName]}.Playbooks where PlaybooksID = @Latest
    BEGIN TRY BEGIN TRAN
        exec {[SchemaName]}.Playbook_CopyInternal @Latest, @POrg, 'Collection', 'Draft', @LName, @Title, @LVersion, @inPlaybookID,
             @Latest, @Latest, @LPubOrg, @LPubName, null, @inBy, @New output
        -- the organisation's own sections, questions and answers come too
        exec {[SchemaName]}.Playbook_CopyContent @inPlaybookID, @New, 1, @inBy

        -- its changes: whatever it holds differently from the version it was copied from
        update n set
            IsIncluded      = case when o.IsIncluded      is distinct from s.IsIncluded      then o.IsIncluded      else n.IsIncluded      end,
            ExclusionReason = case when o.ExclusionReason is distinct from s.ExclusionReason then o.ExclusionReason else n.ExclusionReason end,
            Weighting       = case when o.Weighting       is distinct from s.Weighting       then o.Weighting       else n.Weighting       end,
            Name            = case when o.Name            is distinct from s.Name            then o.Name            else n.Name            end,
            Notes           = coalesce(o.Notes, n.Notes)
        from   {[SchemaName]}.Playbooks_Sections n
        join   {[SchemaName]}.Playbooks_Sections o on o.PlaybooksID = @inPlaybookID and o.SectionKey = n.SectionKey
        join   {[SchemaName]}.Playbooks_Sections s on s.PlaybooksID = @Source and s.SectionKey = n.SectionKey
        where  n.PlaybooksID = @New

        update n set
            IsIncluded             = case when o.IsIncluded             is distinct from s.IsIncluded             then o.IsIncluded             else n.IsIncluded             end,
            ExclusionReason        = case when o.ExclusionReason        is distinct from s.ExclusionReason        then o.ExclusionReason        else n.ExclusionReason        end,
            InclusionBasis         = case when o.InclusionBasis         is distinct from s.InclusionBasis         then o.InclusionBasis         else n.InclusionBasis         end,
            InclusionJustification = case when o.InclusionJustification is distinct from s.InclusionJustification then o.InclusionJustification else n.InclusionJustification end,
            DefaultGroupName       = case when o.DefaultGroupName       is distinct from s.DefaultGroupName       then o.DefaultGroupName       else n.DefaultGroupName       end,
            Title                  = case when o.Title                  is distinct from s.Title                  then o.Title                  else n.Title                  end,
            Question               = case when o.Question               is distinct from s.Question               then o.Question               else n.Question               end,
            QuestionPlain          = case when o.QuestionPlain          is distinct from s.QuestionPlain          then o.QuestionPlain          else n.QuestionPlain          end,
            Guidance               = case when o.Guidance               is distinct from s.Guidance               then o.Guidance               else n.Guidance               end,
            Weighting              = case when o.Weighting              is distinct from s.Weighting              then o.Weighting              else n.Weighting              end,
            MaxScore               = case when o.MaxScore               is distinct from s.MaxScore               then o.MaxScore               else n.MaxScore               end,
            PassScore              = case when o.PassScore              is distinct from s.PassScore              then o.PassScore              else n.PassScore              end,
            PassValue              = case when o.PassValue              is distinct from s.PassValue              then o.PassValue              else n.PassValue              end,
            WarnValue              = case when o.WarnValue              is distinct from s.WarnValue              then o.WarnValue              else n.WarnValue              end,
            MinValue               = case when o.MinValue               is distinct from s.MinValue               then o.MinValue               else n.MinValue               end,
            MaxValue               = case when o.MaxValue               is distinct from s.MaxValue               then o.MaxValue               else n.MaxValue               end,
            ImpactID               = case when o.ImpactID               is distinct from s.ImpactID               then o.ImpactID               else n.ImpactID               end,
            RiskStatement          = case when o.RiskStatement          is distinct from s.RiskStatement          then o.RiskStatement          else n.RiskStatement          end,
            AllowNA                = case when o.AllowNA                is distinct from s.AllowNA                then o.AllowNA                else n.AllowNA                end,
            CommentRequired        = case when o.CommentRequired        is distinct from s.CommentRequired        then o.CommentRequired        else n.CommentRequired        end,
            EvidenceRequired       = case when o.EvidenceRequired       is distinct from s.EvidenceRequired       then o.EvidenceRequired       else n.EvidenceRequired       end,
            Notes                  = coalesce(o.Notes, n.Notes)
        from   {[SchemaName]}.Playbooks_Questions n
        join   {[SchemaName]}.Playbooks_Questions o on o.PlaybooksID = @inPlaybookID and o.QuestionKey = n.QuestionKey
        join   {[SchemaName]}.Playbooks_Questions s on s.PlaybooksID = @Source and s.QuestionKey = n.QuestionKey
        where  n.PlaybooksID = @New

        update n set
            AnswerText       = case when o.AnswerText       is distinct from s.AnswerText       then o.AnswerText       else n.AnswerText       end,
            Score            = case when o.Score            is distinct from s.Score            then o.Score            else n.Score            end,
            RiskLevelID      = case when o.RiskLevelID      is distinct from s.RiskLevelID      then o.RiskLevelID      else n.RiskLevelID      end,
            RequiresComment  = case when o.RequiresComment  is distinct from s.RequiresComment  then o.RequiresComment  else n.RequiresComment  end,
            RequiresEvidence = case when o.RequiresEvidence is distinct from s.RequiresEvidence then o.RequiresEvidence else n.RequiresEvidence end,
            IsIncluded       = case when o.IsIncluded       is distinct from s.IsIncluded       then o.IsIncluded       else n.IsIncluded       end,
            Notes            = coalesce(o.Notes, n.Notes)
        from   {[SchemaName]}.Playbooks_Answer_Options n
        join   {[SchemaName]}.Playbooks_Questions nq on nq.Playbooks_QuestionsID = n.Playbooks_QuestionsID and nq.PlaybooksID = @New
        join   {[SchemaName]}.Playbooks_Questions oq on oq.PlaybooksID = @inPlaybookID and oq.QuestionKey = nq.QuestionKey
        join   {[SchemaName]}.Playbooks_Answer_Options o on o.Playbooks_QuestionsID = oq.Playbooks_QuestionsID and o.OptionKey = n.OptionKey
        join   {[SchemaName]}.Playbooks_Questions sq on sq.PlaybooksID = @Source and sq.QuestionKey = nq.QuestionKey
        join   {[SchemaName]}.Playbooks_Answer_Options s on s.Playbooks_QuestionsID = sq.Playbooks_QuestionsID and s.OptionKey = n.OptionKey

        -- RACI: where the organisation changed a question's owners, its owners replace the new version's
        declare @RaciChanged table (QuestionKey varchar(40) primary key)
        insert @RaciChanged
        select oq.QuestionKey from {[SchemaName]}.Playbooks_Questions oq
        join   {[SchemaName]}.Playbooks_Questions sq on sq.PlaybooksID = @Source and sq.QuestionKey = oq.QuestionKey
        where  oq.PlaybooksID = @inPlaybookID
        and    isnull((select string_agg(concat(r.RACIID, ':', r.GroupName, ':', r.RoleName, ':', r.UsersID), '|') within group (order by r.RACIID, r.GroupName, r.RoleName)
                       from {[SchemaName]}.Playbooks_Question_RACI r where r.Playbooks_QuestionsID = oq.Playbooks_QuestionsID), '')
            <> isnull((select string_agg(concat(r.RACIID, ':', r.GroupName, ':', r.RoleName, ':', r.UsersID), '|') within group (order by r.RACIID, r.GroupName, r.RoleName)
                       from {[SchemaName]}.Playbooks_Question_RACI r where r.Playbooks_QuestionsID = sq.Playbooks_QuestionsID), '')
        delete r from {[SchemaName]}.Playbooks_Question_RACI r
        join   {[SchemaName]}.Playbooks_Questions nq on nq.Playbooks_QuestionsID = r.Playbooks_QuestionsID and nq.PlaybooksID = @New
        where  nq.QuestionKey in (select QuestionKey from @RaciChanged)
        insert into {[SchemaName]}.Playbooks_Question_RACI (StatusID, OrganisationsID, Playbooks_QuestionsID, RACIID, GroupName, GroupsID, RoleName, UsersID, IsRequired, Notes, Created, CreatedBy)
        select r.StatusID, @POrg, nq.Playbooks_QuestionsID, r.RACIID, r.GroupName, r.GroupsID, r.RoleName, r.UsersID, r.IsRequired, r.Notes, @Now, @inBy
        from   {[SchemaName]}.Playbooks_Question_RACI r
        join   {[SchemaName]}.Playbooks_Questions oq on oq.Playbooks_QuestionsID = r.Playbooks_QuestionsID and oq.PlaybooksID = @inPlaybookID
        join   {[SchemaName]}.Playbooks_Questions nq on nq.PlaybooksID = @New and nq.QuestionKey = oq.QuestionKey
        where  oq.QuestionKey in (select QuestionKey from @RaciChanged)
    COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW; END CATCH
END

select * from {[SchemaName]}.Playbooks_View where PlaybooksID = @New
return 0
GO
