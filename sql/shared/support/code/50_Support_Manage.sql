-- Code: Procedure  Support_Manage  v1.0  Help & support tickets: raise one, reply, change its status (support staff), mark it as read
CREATE OR ALTER PROCEDURE {[SchemaName]}.Support_Manage (
        @inCmd          varchar(20),            -- CREATE | REPLY | SETSTATUS | READ
        @inTicketID     nvarchar(20)   = null,  -- REPLY, SETSTATUS, READ
        @inType         nvarchar(100)  = null,  -- CREATE: a SupportType kName (Feedback, Issue)
        @inCategory     nvarchar(100)  = null,  -- CREATE: a kName in Support<Type> (Information, Feature, Other / High, Medium, Low)
        @inSubject      nvarchar(200)  = null,  -- CREATE
        @inPageUrl      nvarchar(400)  = null,  -- CREATE: the screen they were on
        @inBody         nvarchar(max)  = null,  -- CREATE, REPLY: the message (HTML, already cleaned by the portal)
        @inStatus       nvarchar(100)  = null,  -- SETSTATUS: a SupportStatus kName (Open, InProgress, Closed ...)
        @inBy           varchar(60)    = 'System'
)
as
--[Purpose : the support conversation. Anyone signed in raises tickets and talks on their own; support staff (Portal
--[          Admins) see and answer every ticket in the product and change its status. A person's own messages are
--[          theirs (the real person, never a persona). Raising one sets the status to Submitted; when the raiser writes
--[          on a Closed ticket it opens again. Each message and status change is a Support_Messages row (who and when).
--[          Read marks (RaiserReadDate / SupportReadDate) drive the notification bell.
--[          Returns the ticket.
--[1.0              26/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Now datetime = getdate(), @Me nvarchar(20), @MyOrg nvarchar(20), @IsSupport bit = 0, @SecError varchar(400),
        @TypeID nvarchar(20), @CatID nvarchar(20), @StatusID nvarchar(20), @Raiser nvarchar(20), @OldStatus nvarchar(100),
        @Number int, @FromSupport bit, @Label nvarchar(100)

if {[SchemaName]}.Session_IsPortal() = 1 BEGIN
    set @SecError = {[SchemaName]}.Session_Check('Support_Manage', @inCmd, null, null)
    if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
    if isnull(cast(SESSION_CONTEXT(N'{[SchemaName]}.Persona') as int), 0) = 1 and @inCmd <> 'READ'
    BEGIN raiserror('You are viewing as another user. End the persona to write on a ticket as yourself.', 16, 1); return 1; END
    -- always the real person (a Portal Admin viewing as someone is still themselves)
    set @Me    = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.RealUsersID') as nvarchar(20)), cast(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') as nvarchar(20)))
    set @MyOrg = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.RealOrgID') as nvarchar(20)), cast(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') as nvarchar(20)))
    set @IsSupport = case when isnull(cast(SESSION_CONTEXT(N'{[SchemaName]}.RealRole') as varchar(50)), cast(SESSION_CONTEXT(N'{[SchemaName]}.Role') as varchar(50))) = 'PortalAdmin' then 1 else 0 end
    set @inBy  = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.RealUserID') as varchar(60)), cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
END
ELSE BEGIN
    -- scripts: act as the System user of the System organisation, as support
    select top 1 @Me = UsersID, @MyOrg = OrganisationsID from {[SchemaName]}.Users where OrganisationsID = {[SchemaName]}.GETOrganisationID('GETID', '/System') order by ID
    set @IsSupport = 1
END
if @Me is null BEGIN raiserror('Please sign in.', 16, 1); return 1; END

---------------------------------------------------------------------------------------------- CREATE
if @inCmd = 'CREATE' BEGIN
    select @TypeID = KeywordsID from {[SchemaName]}.Keywords where kCategoryName = 'SupportType' and kName = @inType
    select @CatID  = KeywordsID from {[SchemaName]}.Keywords where kCategoryName = concat('Support', @inType) and kName = @inCategory
    if @TypeID is null or @CatID is null BEGIN raiserror('Choose what this is about and how it should be treated.', 16, 1); return 1; END
    set @inSubject = nullif(trim(@inSubject), '')
    if @inSubject is null BEGIN raiserror('Give it a short subject.', 16, 1); return 1; END
    if nullif(trim(@inBody), '') is null BEGIN raiserror('Describe what you would like to tell us.', 16, 1); return 1; END
    set @StatusID = {[SchemaName]}.KW('SupportStatus', 'Submitted')

    BEGIN TRAN
    select @Number = isnull(max(TicketNumber), 0) + 1 from {[SchemaName]}.Support_Tickets with (updlock, holdlock)
    insert into {[SchemaName]}.Support_Tickets (StatusID, OrganisationsID, TicketNumber, TypeID, CategoryID, TicketStatusID, Subject, PageUrl,
                                               RaisedByUsersID, LastMessageDate, LastFromSupport, RaiserReadDate, Created, CreatedBy)
    values ({[SchemaName]}.KW('RecordState', 'Active'), @MyOrg, @Number, @TypeID, @CatID, @StatusID, @inSubject, nullif(trim(@inPageUrl), ''),
            @Me, @Now, 0, @Now, @Now, @inBy)
    select @inTicketID = Support_TicketsID from {[SchemaName]}.Support_Tickets where TicketNumber = @Number
    insert into {[SchemaName]}.Support_Messages (StatusID, OrganisationsID, Support_TicketsID, AuthorUsersID, FromSupport, Body, StatusChange, Created, CreatedBy)
    values ({[SchemaName]}.KW('RecordState', 'Active'), @MyOrg, @inTicketID, @Me, 0, @inBody, N'Submitted', @Now, @inBy)
    COMMIT
END

---------------------------------------------------------------------------------------------- the ticket, for the rest
ELSE BEGIN
    select @Raiser = t.RaisedByUsersID, @OldStatus = s.kName
    from   {[SchemaName]}.Support_Tickets t join {[SchemaName]}.Keywords s on s.KeywordsID = t.TicketStatusID
    where  t.Support_TicketsID = @inTicketID
    if @Raiser is null or (@Raiser <> @Me and @IsSupport = 0) BEGIN raiserror('That ticket was not found.', 16, 1); return 1; END
    -- support staff answering someone else's ticket write as support; on their own ticket they are the raiser
    set @FromSupport = case when @IsSupport = 1 and @Raiser <> @Me then 1 else 0 end

    if @inCmd = 'REPLY' BEGIN
        if nullif(trim(@inBody), '') is null BEGIN raiserror('Write a message first.', 16, 1); return 1; END
        BEGIN TRAN
        insert into {[SchemaName]}.Support_Messages (StatusID, OrganisationsID, Support_TicketsID, AuthorUsersID, FromSupport, Body, Created, CreatedBy)
        values ({[SchemaName]}.KW('RecordState', 'Active'), @MyOrg, @inTicketID, @Me, @FromSupport, @inBody, @Now, @inBy)
        update {[SchemaName]}.Support_Tickets
        set    LastMessageDate = @Now, LastFromSupport = @FromSupport,
               RaiserReadDate  = case when @FromSupport = 0 then @Now else RaiserReadDate end,
               SupportReadDate = case when @FromSupport = 1 then @Now else SupportReadDate end,
               Modified = @Now, ModifiedBy = @inBy
        where  Support_TicketsID = @inTicketID
        -- the raiser writing on a closed ticket opens it again
        if @FromSupport = 0 and @OldStatus = 'Closed' BEGIN
            select @Label = coalesce(nullif(kDescription, ''), kName) from {[SchemaName]}.Keywords where kCategoryName = 'SupportStatus' and kName = 'Open'
            update {[SchemaName]}.Support_Tickets set TicketStatusID = {[SchemaName]}.KW('SupportStatus', 'Open'), ClosedDate = null where Support_TicketsID = @inTicketID
            insert into {[SchemaName]}.Support_Messages (StatusID, OrganisationsID, Support_TicketsID, AuthorUsersID, FromSupport, StatusChange, Created, CreatedBy)
            values ({[SchemaName]}.KW('RecordState', 'Active'), @MyOrg, @inTicketID, @Me, 0, @Label, @Now, @inBy)
        END
        COMMIT
    END

    else if @inCmd = 'SETSTATUS' BEGIN
        if @IsSupport = 0 BEGIN raiserror('Only support staff can change the status.', 16, 1); return 1; END
        select @StatusID = KeywordsID, @Label = coalesce(nullif(kDescription, ''), kName)
        from   {[SchemaName]}.Keywords where kCategoryName = 'SupportStatus' and kName = @inStatus
        if @StatusID is null BEGIN raiserror('Unknown status.', 16, 1); return 1; END
        if @inStatus <> @OldStatus BEGIN
            BEGIN TRAN
            update {[SchemaName]}.Support_Tickets
            set    TicketStatusID = @StatusID, ClosedDate = case when @inStatus = 'Closed' then @Now end,
                   LastMessageDate = @Now, LastFromSupport = @FromSupport,
                   SupportReadDate = case when @FromSupport = 1 then @Now else SupportReadDate end,
                   RaiserReadDate  = case when @FromSupport = 0 then @Now else RaiserReadDate end,
                   Modified = @Now, ModifiedBy = @inBy
            where  Support_TicketsID = @inTicketID
            insert into {[SchemaName]}.Support_Messages (StatusID, OrganisationsID, Support_TicketsID, AuthorUsersID, FromSupport, StatusChange, Created, CreatedBy)
            values ({[SchemaName]}.KW('RecordState', 'Active'), @MyOrg, @inTicketID, @Me, @FromSupport, @Label, @Now, @inBy)
            COMMIT
        END
    END

    else if @inCmd = 'READ' BEGIN
        -- no change to Modified: reading is not an edit (the trigger still archives it when auditing is on)
        if @Raiser = @Me
            update {[SchemaName]}.Support_Tickets set RaiserReadDate = @Now where Support_TicketsID = @inTicketID
        else
            update {[SchemaName]}.Support_Tickets set SupportReadDate = @Now where Support_TicketsID = @inTicketID
    END

    else BEGIN raiserror('Unknown command %s.', 16, 1, @inCmd); return 1; END
END

select Support_TicketsID, TicketNumber from {[SchemaName]}.Support_Tickets where Support_TicketsID = @inTicketID
return 0
