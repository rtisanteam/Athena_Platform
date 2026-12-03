-- Code: Procedure  Playbook_Manage  v2.2  The life of a playbook: submit to the Store, approve or reject, download, new version, workbooks
CREATE OR ALTER PROCEDURE {[SchemaName]}.Playbook_Manage (
        @inCmd          varchar(20),                -- SUBMIT | APPROVE | REJECT | DOWNLOAD | NEWVERSION | CREATEWORKBOOK | RENAMEWORKBOOK | MOVEWORKBOOK | RETIRE
        @inPlaybookID   nvarchar(20),               -- the playbook acted on
        @inType         varchar(20)   = null,       -- SUBMIT: Configure | Customise | ComingSoon (what downloaders may do)
        @inPrice        decimal(10,2) = null,       -- SUBMIT: the download price (default 0)
        @inReason       nvarchar(1000) = null,      -- REJECT (required), APPROVE (a note), RETIRE
        @inCustomise    bit           = 0,          -- DOWNLOAD: 1 = take a Customise copy (only if the Store entry allows it)
        @inMajor        bit           = 0,          -- NEWVERSION: 1 = the next major version (2.0), else the next minor one (1.1)
        @inTitle        nvarchar(200) = null,       -- CREATEWORKBOOK, RENAMEWORKBOOK: its name (unique among the organisation's workbooks)
        @inDueDate      date          = null,       -- CREATEWORKBOOK
        @inIsLive       bit           = 0,          -- CREATEWORKBOOK: a standing workbook
        @inToPlaybookID nvarchar(20)  = null,       -- MOVEWORKBOOK: the newer Library version to move to
        @inBy           varchar(60)   = 'System'
)
as
--[Purpose : the life of a playbook. Store = offered to the community (run by the Store owner, Store_OwnerID); Library =
--[          an organisation's own playbooks; Workbook = a playbook in use. All three use the same tables.
--[    SUBMIT          a Library playbook (Draft or Rejected) is copied to the Store as Submitted; the Library one becomes read-only
--[    APPROVE         (the Store owner) a Submitted Store entry is Published; the Store entry it replaces is Superseded
--[    REJECT          (the Store owner) with a reason; the Library playbook can be changed and submitted again
--[    DOWNLOAD        a Published Store entry into the caller's Library (Configure, or Customise if the entry allows it);
--[                    it keeps the link to the Store entry, so the publisher's usage counts include it
--[    NEWVERSION      a read-only Library playbook is copied as the next version (1.1, or 2.0) to change and submit again
--[    CREATEWORKBOOK  a Library playbook into a workbook (the workbook is a snapshot: later changes never reach it); its
--[                    name must be unique among the organisation's workbooks (no name given: the playbook's, numbered)
--[    RENAMEWORKBOOK  a workbook's name changes (unique among the organisation's workbooks)
--[    MOVEWORKBOOK    a workbook nobody has started yet moves to a newer version of its Library playbook
--[    RETIRE          a Library playbook or a Store entry is retired (never deleted: the usage counts read it)
--[          Each action is written to the top of the notes history of the playbooks it touches (Notes_Log).
--[1.0              23/11/26    Rab / Claude    Initial release (the CFGC restructure)
--[2.1              24/11/26    Rab / Claude    every action logged in the notes history
--[2.2              01/12/26    Rab / Claude    workbook names unique in the organisation ("otherwise it's going to get really
--[                                             confusing"); RENAMEWORKBOOK
set nocount on
set xact_abort on
declare @Org nvarchar(20), @Level varchar(20), @Status varchar(20), @Type varchar(20), @ReadOnly bit, @Store nvarchar(20) = {[SchemaName]}.Store_OwnerID(),
        @Caller nvarchar(20) = cast(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') as nvarchar(20)), @New nvarchar(20), @Now datetime = getdate(),
        @Active nvarchar(20) = {[SchemaName]}.KW('RecordState', 'Active'), @Major int, @Minor int, @Name nvarchar(80), @Msg nvarchar(400), @Ver varchar(20), @Log nvarchar(2000)
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('SUBMIT', 'APPROVE', 'REJECT', 'DOWNLOAD', 'NEWVERSION', 'CREATEWORKBOOK', 'RENAMEWORKBOOK', 'MOVEWORKBOOK', 'RETIRE')
BEGIN raiserror('Use SUBMIT, APPROVE, REJECT, DOWNLOAD, NEWVERSION, CREATEWORKBOOK, RENAMEWORKBOOK, MOVEWORKBOOK or RETIRE.', 16, 1); return 1; END
select @Org = p.OrganisationsID, @Level = {[SchemaName]}.KWName(p.LevelID), @Status = {[SchemaName]}.KWName(p.PublishStatusID),
       @Type = {[SchemaName]}.KWName(p.PlaybookTypeID), @ReadOnly = p.IsReadOnly, @Major = p.VersionMajor, @Minor = p.VersionMinor, @Name = p.ShortName
from   {[SchemaName]}.Playbooks p where p.PlaybooksID = @inPlaybookID
if @Org is null BEGIN raiserror('Playbook not found.', 16, 1); return 1; END
set @Ver = concat(@Major, '.', @Minor)
-- who may: an organisation administrator of the playbook's organisation (the downloader's, for DOWNLOAD)
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('Playbook_Manage', @inCmd, case when @inCmd = 'DOWNLOAD' then isnull(@Caller, @Org) else @Org end, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if @inCmd in ('APPROVE', 'REJECT') and {[SchemaName]}.Session_IsPortal() = 1 and isnull(@Caller, '') <> @Store
BEGIN raiserror('Only the Store''s own organisation can approve or reject a submission.', 16, 1); return 1; END

BEGIN TRY
if @inCmd = 'SUBMIT' BEGIN
    if @Level <> 'Library' throw 50000, N'Submit a playbook from your Library.', 1
    if isnull(@Status, 'Draft') not in ('Draft', 'Rejected') throw 50000, N'This playbook has already been submitted. Make a new version to change it.', 1
    if exists (select 1 from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID and StorePlaybooksID is not null and IsCustomised = 0)
        throw 50000, N'This playbook was downloaded from the Store: only your own playbooks (or a Customise copy) can be submitted.', 1
    set @inType = isnull(nullif(trim(@inType), ''), 'Configure')
    if @inType not in ('Configure', 'Customise', 'ComingSoon') throw 50000, N'Choose what downloaders may do: Configure, Customise or Coming soon.', 1
    if not exists (select 1 from {[SchemaName]}.Playbooks_Questions where PlaybooksID = @inPlaybookID and IsIncluded = 1) and @inType <> 'ComingSoon'
        throw 50000, N'The playbook has no questions yet.', 1
    BEGIN TRAN
    insert into {[SchemaName]}.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Title, Description, Summary, StandardName, StandardVersion,
           VersionMajor, VersionMinor, PlaybookTypeID, PublishStatusID, SourcePlaybooksID, PreviousVersionID, PublisherOrganisationsID, IsReadOnly,
           SubmittedDate, SubmittedBy, Price, Currency, Created, CreatedBy)
    select @Active, @Store, {[SchemaName]}.KW('PlaybookLevel', 'Store'), ShortName, Title, Description, Summary, StandardName, StandardVersion,
           VersionMajor, VersionMinor, {[SchemaName]}.KW('PlaybookType', @inType), {[SchemaName]}.KW('PublishStatus', 'Submitted'), PlaybooksID,
           null, @Org, 1, @Now, @inBy, isnull(@inPrice, Price), Currency, @Now, @inBy
    from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
    select top 1 @New = PlaybooksID from {[SchemaName]}.Playbooks where SourcePlaybooksID = @inPlaybookID and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Store') order by ID desc
    exec {[SchemaName]}.Playbook_CopyTree @inFromID = @inPlaybookID, @inToID = @New, @inBy = @inBy
    update {[SchemaName]}.Playbooks set PublishStatusID = {[SchemaName]}.KW('PublishStatus', 'Submitted'), PlaybookTypeID = {[SchemaName]}.KW('PlaybookType', @inType),
           IsReadOnly = 1, SubmittedDate = @Now, SubmittedBy = @inBy, ReviewedDate = null, ReviewedBy = null, ReviewReason = null,
           Price = isnull(@inPrice, Price), Modified = @Now, ModifiedBy = @inBy
    where  PlaybooksID = @inPlaybookID
    set @Log = concat(N'Version ', @Ver, N' submitted to the Store for review (', case @inType when 'ComingSoon' then N'Coming soon' when 'Customise' then N'Customise' else N'Configure only' end,
                      N', ', case when isnull(@inPrice, 0) = 0 then N'free' else format(@inPrice, '0.00') end, N').')
    exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Log, null, @inBy
    exec {[SchemaName]}.Notes_Log 'Playbooks', @New, @Log, null, @inBy
    COMMIT
END

if @inCmd in ('APPROVE', 'REJECT') BEGIN
    if @Level <> 'Store' or @Status <> 'Submitted' throw 50000, N'Only a submitted Store entry can be approved or rejected.', 1
    if @inCmd = 'REJECT' and nullif(trim(@inReason), '') is null throw 50000, N'Give the reason it is rejected.', 1
    declare @From nvarchar(20) = (select SourcePlaybooksID from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID),
            @Publisher nvarchar(20) = (select PublisherOrganisationsID from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID)
    BEGIN TRAN
    if @inCmd = 'APPROVE' BEGIN
        -- the Store entry it replaces: the same playbook (short name and publisher) published before
        update {[SchemaName]}.Playbooks set PublishStatusID = {[SchemaName]}.KW('PublishStatus', 'Superseded'), Modified = @Now, ModifiedBy = @inBy
        where  LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Store') and PublisherOrganisationsID = @Publisher and ShortName = @Name
        and    PublishStatusID = {[SchemaName]}.KW('PublishStatus', 'Published') and PlaybooksID <> @inPlaybookID
        update {[SchemaName]}.Playbooks set PublishStatusID = {[SchemaName]}.KW('PublishStatus', 'Published'), StorePlaybooksID = PlaybooksID,
               PreviousVersionID = (select top 1 x.PlaybooksID from {[SchemaName]}.Playbooks x where x.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Store')
                                    and x.PublisherOrganisationsID = @Publisher and x.ShortName = @Name and x.PublishStatusID = {[SchemaName]}.KW('PublishStatus', 'Superseded')
                                    order by x.VersionMajor desc, x.VersionMinor desc, x.ID desc),
               ReviewedDate = @Now, ReviewedBy = @inBy, ReviewReason = nullif(trim(@inReason), ''), PublishedDate = @Now, Modified = @Now, ModifiedBy = @inBy
        where  PlaybooksID = @inPlaybookID
        update {[SchemaName]}.Playbooks set PublishStatusID = {[SchemaName]}.KW('PublishStatus', 'Published'), PublishedDate = @Now,
               ReviewedDate = @Now, ReviewedBy = @inBy, ReviewReason = nullif(trim(@inReason), ''), Modified = @Now, ModifiedBy = @inBy
        where  PlaybooksID = @From
    END
    ELSE BEGIN
        update {[SchemaName]}.Playbooks set PublishStatusID = {[SchemaName]}.KW('PublishStatus', 'Rejected'), ReviewedDate = @Now, ReviewedBy = @inBy,
               ReviewReason = trim(@inReason), Modified = @Now, ModifiedBy = @inBy
        where  PlaybooksID in (@inPlaybookID, @From)
        -- the Library playbook can be put right and submitted again
        update {[SchemaName]}.Playbooks set IsReadOnly = 0 where PlaybooksID = @From
    END
    set @Log = case when @inCmd = 'APPROVE' then concat(N'Version ', @Ver, N' published in the Store.')
                    else concat(N'Version ', @Ver, N' rejected by the Store: it can be changed and submitted again.') end
    exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Log, @inReason, @inBy
    if @From is not null exec {[SchemaName]}.Notes_Log 'Playbooks', @From, @Log, @inReason, @inBy
    COMMIT
    set @New = @inPlaybookID
END

if @inCmd = 'DOWNLOAD' BEGIN
    if @Level <> 'Store' throw 50000, N'Download a playbook from the Store.', 1
    if @Type = 'ComingSoon' throw 50000, N'This playbook is coming soon: it cannot be downloaded yet.', 1
    if isnull(@Status, '') <> 'Published' throw 50000, N'This Store entry is not available to download.', 1
    if @inCustomise = 1 and @Type <> 'Customise' throw 50000, N'The publisher allows this playbook to be configured only, not customised.', 1
    set @Caller = isnull(@Caller, @Org)
    if exists (select 1 from {[SchemaName]}.Playbooks where OrganisationsID = @Caller and StorePlaybooksID = @inPlaybookID
               and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Library') and isnull(PublishStatusID, '') <> {[SchemaName]}.KW('PublishStatus', 'Retired'))
        throw 50000, N'This version is already in your Library.', 1
    BEGIN TRAN
    insert into {[SchemaName]}.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Title, Description, Summary, StandardName, StandardVersion,
           VersionMajor, VersionMinor, PlaybookTypeID, PublishStatusID, SourcePlaybooksID, StorePlaybooksID, PublisherOrganisationsID, IsCustomised,
           IsReadOnly, Price, Currency, Created, CreatedBy)
    select @Active, @Caller, {[SchemaName]}.KW('PlaybookLevel', 'Library'), ShortName, Title, Description, Summary, StandardName, StandardVersion,
           VersionMajor, VersionMinor, PlaybookTypeID, null, PlaybooksID, PlaybooksID, PublisherOrganisationsID, @inCustomise, 0, Price, Currency, @Now, @inBy
    from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
    select top 1 @New = PlaybooksID from {[SchemaName]}.Playbooks where OrganisationsID = @Caller and StorePlaybooksID = @inPlaybookID
    and    LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Library') order by ID desc
    exec {[SchemaName]}.Playbook_CopyTree @inFromID = @inPlaybookID, @inToID = @New, @inBy = @inBy
    set @Log = concat(N'Version ', @Ver, N' downloaded from the Store', case when @inCustomise = 1 then N' as a customised copy.' else N' to configure.' end)
    exec {[SchemaName]}.Notes_Log 'Playbooks', @New, @Log, null, @inBy
    COMMIT
END

if @inCmd = 'NEWVERSION' BEGIN
    if @Level <> 'Library' throw 50000, N'Make a new version of a playbook in your Library.', 1
    if @ReadOnly = 0 and isnull(@Status, 'Draft') = 'Draft' throw 50000, N'This playbook can still be changed: no new version is needed.', 1
    BEGIN TRAN
    insert into {[SchemaName]}.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Title, Description, Summary, StandardName, StandardVersion,
           VersionMajor, VersionMinor, PlaybookTypeID, PublishStatusID, SourcePlaybooksID, StorePlaybooksID, PreviousVersionID, PublisherOrganisationsID,
           IsCustomised, IsReadOnly, Price, Currency, Created, CreatedBy)
    select @Active, OrganisationsID, LevelID, ShortName, Title, Description, Summary, StandardName, StandardVersion,
           case when @inMajor = 1 then VersionMajor + 1 else VersionMajor end, case when @inMajor = 1 then 0 else VersionMinor + 1 end,
           PlaybookTypeID, {[SchemaName]}.KW('PublishStatus', 'Draft'), SourcePlaybooksID, StorePlaybooksID, PlaybooksID, PublisherOrganisationsID,
           IsCustomised, 0, Price, Currency, @Now, @inBy
    from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
    select top 1 @New = PlaybooksID from {[SchemaName]}.Playbooks where PreviousVersionID = @inPlaybookID and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Library') order by ID desc
    exec {[SchemaName]}.Playbook_CopyTree @inFromID = @inPlaybookID, @inToID = @New, @inBy = @inBy
    declare @NewVer varchar(20) = case when @inMajor = 1 then concat(@Major + 1, '.0') else concat(@Major, '.', @Minor + 1) end
    set @Log = concat(N'Version ', @NewVer, N' made from version ', @Ver, N'.')
    exec {[SchemaName]}.Notes_Log 'Playbooks', @New, @Log, null, @inBy
    set @Log = concat(N'New version ', @NewVer, N' made from it.')
    exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Log, null, @inBy
    COMMIT
END

if @inCmd = 'CREATEWORKBOOK' BEGIN
    if @Level <> 'Library' throw 50000, N'Create a workbook from a playbook in your Library.', 1
    if @Type = 'ComingSoon' throw 50000, N'This playbook is coming soon: it cannot be used yet.', 1
    BEGIN TRAN
    -- the name: unique among the organisation's workbooks (2.2); none given: the playbook's, numbered if it is taken
    declare @WbName nvarchar(200) = nullif(trim(@inTitle), ''), @Base nvarchar(200), @n int = 1
    if @WbName is not null BEGIN
        if exists (select 1 from {[SchemaName]}.Playbooks with (updlock, holdlock) where OrganisationsID = @Org
                   and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Workbook') and trim(Title) = @WbName)
        BEGIN
            set @Msg = concat(N'There is a workbook called "', @WbName, N'" already: give this one another name.');
            throw 50000, @Msg, 1
        END
    END
    else BEGIN
        select @Base = left(coalesce(nullif(trim(Title), ''), ShortName), 190) from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
        set @WbName = @Base
        while exists (select 1 from {[SchemaName]}.Playbooks with (updlock, holdlock) where OrganisationsID = @Org
                      and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Workbook') and trim(Title) = @WbName)
        BEGIN set @n += 1; set @WbName = concat(@Base, N' (', @n, N')'); END
    END
    insert into {[SchemaName]}.Playbooks (StatusID, OrganisationsID, LevelID, ShortName, Title, Description, Summary, StandardName, StandardVersion,
           VersionMajor, VersionMinor, PlaybookTypeID, SourcePlaybooksID, StorePlaybooksID, PublisherOrganisationsID, IsCustomised, IsReadOnly,
           DueDate, IsLive, Price, Currency, Created, CreatedBy)
    select @Active, OrganisationsID, {[SchemaName]}.KW('PlaybookLevel', 'Workbook'), ShortName, @WbName,
           Description, Summary, StandardName, StandardVersion, VersionMajor, VersionMinor, PlaybookTypeID, PlaybooksID, StorePlaybooksID,
           PublisherOrganisationsID, IsCustomised, 0, @inDueDate, @inIsLive, Price, Currency, @Now, @inBy
    from   {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
    select top 1 @New = PlaybooksID from {[SchemaName]}.Playbooks where SourcePlaybooksID = @inPlaybookID and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Workbook') order by ID desc
    exec {[SchemaName]}.Playbook_CopyTree @inFromID = @inPlaybookID, @inToID = @New, @inBy = @inBy
    set @Log = concat(N'Workbook created from ', @Name, N' version ', @Ver, N'.')
    exec {[SchemaName]}.Notes_Log 'Playbooks', @New, @Log, null, @inBy
    set @Log = concat(N'Workbook "', (select Title from {[SchemaName]}.Playbooks where PlaybooksID = @New), N'" created from it.')
    exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Log, null, @inBy
    COMMIT
END

if @inCmd = 'RENAMEWORKBOOK' BEGIN
    if @Level <> 'Workbook' throw 50000, N'Only a workbook can be renamed here.', 1
    declare @NewName nvarchar(200) = nullif(trim(@inTitle), ''), @OldName nvarchar(200) = (select Title from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID)
    if @NewName is null throw 50000, N'Give the workbook a name.', 1
    BEGIN TRAN
    if exists (select 1 from {[SchemaName]}.Playbooks with (updlock, holdlock) where OrganisationsID = @Org and PlaybooksID <> @inPlaybookID
               and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Workbook') and trim(Title) = @NewName)
    BEGIN
        set @Msg = concat(N'There is a workbook called "', @NewName, N'" already: choose another name.');
        throw 50000, @Msg, 1
    END
    update {[SchemaName]}.Playbooks set Title = @NewName, Modified = @Now, ModifiedBy = @inBy where PlaybooksID = @inPlaybookID
    set @Log = concat(N'Renamed from "', @OldName, N'" to "', @NewName, N'".')
    exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Log, null, @inBy
    COMMIT
    set @New = @inPlaybookID
END

if @inCmd = 'MOVEWORKBOOK' BEGIN
    if @Level <> 'Workbook' throw 50000, N'Move a workbook.', 1
    if exists (select 1 from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID and StartedDate is not null)
        throw 50000, N'This workbook has been started, so it stays on the version it was created with.', 1
    if not exists (select 1 from {[SchemaName]}.Playbooks t where t.PlaybooksID = @inToPlaybookID and t.OrganisationsID = @Org
                   and t.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Library') and t.ShortName = @Name
                   and (t.VersionMajor > @Major or (t.VersionMajor = @Major and t.VersionMinor > @Minor)))
        throw 50000, N'Choose a newer version of this playbook from your Library.', 1
    BEGIN TRAN
    update w set SourcePlaybooksID = t.PlaybooksID, StorePlaybooksID = t.StorePlaybooksID, VersionMajor = t.VersionMajor, VersionMinor = t.VersionMinor,
                 Description = t.Description, Modified = @Now, ModifiedBy = @inBy
    from   {[SchemaName]}.Playbooks w join {[SchemaName]}.Playbooks t on t.PlaybooksID = @inToPlaybookID
    where  w.PlaybooksID = @inPlaybookID
    exec {[SchemaName]}.Playbook_CopyTree @inFromID = @inToPlaybookID, @inToID = @inPlaybookID, @inBy = @inBy
    set @Log = concat(N'Moved from version ', @Ver, N' to version ', (select concat(VersionMajor, '.', VersionMinor) from {[SchemaName]}.Playbooks where PlaybooksID = @inToPlaybookID), N'.')
    exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Log, null, @inBy
    COMMIT
    set @New = @inPlaybookID
END

if @inCmd = 'RETIRE' BEGIN
    if @Level = 'Workbook' throw 50000, N'A workbook is not retired: mark it complete.', 1
    update {[SchemaName]}.Playbooks set PublishStatusID = {[SchemaName]}.KW('PublishStatus', 'Retired'), IsReadOnly = 1,
           ReviewReason = coalesce(nullif(trim(@inReason), ''), ReviewReason), Modified = @Now, ModifiedBy = @inBy
    where  PlaybooksID = @inPlaybookID
    set @Log = concat(N'Version ', @Ver, N' retired.')
    exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID, @Log, @inReason, @inBy
    set @New = @inPlaybookID
END

select * from {[SchemaName]}.Playbooks_View where PlaybooksID = isnull(@New, @inPlaybookID)
return 0
END TRY
BEGIN CATCH
    if @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH
