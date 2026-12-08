-- Code: Procedure  Public_Visit  v1.2  An organisation's public page for visitors who are not signed in: the page, what it offers, registering, signing in, feedback
CREATE OR ALTER PROCEDURE {[SchemaName]}.Public_Visit (
        @inCmd          varchar(20),                -- PAGE | OFFERS | GROUPS | REGISTER | ACCOUNT | FEEDBACK
        @inCode         varchar(20),                -- the page's address code, e.g. JERLS
        @inFirstName    varchar(30)    = null,      -- REGISTER
        @inLastName     varchar(30)    = null,      -- REGISTER
        @inEmail        varchar(100)   = null,      -- REGISTER, ACCOUNT, FEEDBACK
        @inName         nvarchar(100)  = null,      -- FEEDBACK
        @inMessage      nvarchar(2000) = null,      -- FEEDBACK
        @inConsent      bit            = 0,         -- REGISTER: the visitor ticked the consent
        @inFrom         varchar(60)    = null       -- the visitor's IP address (limits how often one address can register or comment)
)
as
--[Purpose : Rab, 5 Dec 2026 (docs/public-offer-design.md, phase 1): "certain workbooks for direct public consumption
--[          without needing to log in ... as lead gen to offer short diagnostics". Everything a visitor who is not signed
--[          in can do, and nothing else (Security_Permissions: Public). The page is found by its address code only, and
--[          answers only when it is switched on.
--[    PAGE      the page: organisation, logo, title, welcome, contact details, what is switched on, and the company code
--[              people who register sign in with
--[    OFFERS    the workbooks it offers (Public_Workbooks, IsPublic): this organisation's and those of the organisations
--[              above it, so a community shows what the organisation it belongs to offers
--[    REGISTER  a visitor registers: a user with a login and no password, in the organisation people join (Public_Pages
--[              JoinOrganisationsID, else the page's). Returns the company code and user ID; the portal then runs account
--[              set-up (Session_BeginSetup: a code proves the email, then they choose a password). Someone who registered
--[              before but never finished can start again; someone with a password is asked to sign in.
--[              At most 5 registrations an hour from one address.
--[    ACCOUNT   the company code and user ID for an email address in the organisation people join, for signing in with an
--[              email address on the public page (no row when there is none: the sign-in then fails as any other)
--[    FEEDBACK  a comment (Public_Feedback), when the page takes them. At most 5 an hour from one address.
--[1.0              05/12/26    Rab / Claude    Initial release
--[1.1              05/12/26    Rab / Claude    OFFERS gives each its group (GroupName: the page shows one group at a time)
--[1.2              05/12/26    Rab / Claude    PAGE gives the quote; GROUPS: each group's introduction (Public_Groups)
set nocount on
set xact_abort on
declare @PageID nvarchar(20), @Org nvarchar(20), @Join nvarchar(20), @IsOn bit, @RegOn bit, @FbOn bit, @Now datetime = getdate(),
        @Active nvarchar(20) = {[SchemaName]}.KW('RecordState', 'Active'), @UserID nvarchar(20), @Account nvarchar(60), @LoginsID nvarchar(20),
        @UCode varchar(30), @n int = 1

-- the security check: Public, so a visitor's portal connection may call it without a session
declare @Sec varchar(400) = {[SchemaName]}.Session_Check('Public_Visit', @inCmd, null, null)
if @Sec is not null BEGIN raiserror('%s', 16, 1, @Sec); return 1; END

set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('PAGE', 'OFFERS', 'GROUPS', 'REGISTER', 'ACCOUNT', 'FEEDBACK') BEGIN raiserror('Unknown command %s.', 16, 1, @inCmd); return 1; END

select @PageID = Public_PagesID, @Org = OrganisationsID, @Join = isnull(JoinOrganisationsID, OrganisationsID), @IsOn = IsOn,
       @RegOn = RegisterOn, @FbOn = FeedbackOn
from   {[SchemaName]}.Public_Pages where PublicCode = upper(trim(@inCode)) and StatusID = @Active
if @PageID is null or @IsOn = 0 or not exists (select 1 from {[SchemaName]}.Organisations where OrganisationsID = @Org and StatusID = @Active)
BEGIN raiserror('This page is not available.', 16, 1); return 1; END

---------------------------------------------------------------------------------------------- PAGE
if @inCmd = 'PAGE' BEGIN
    select PublicCode = p.PublicCode, Organisation = o.oName, LogoPath = o.oLogoPath, Title = coalesce(nullif(p.Title, ''), o.oName), p.Welcome,
           p.ContactName, ContactEmail = coalesce(nullif(p.ContactEmail, ''), o.oEmail), ContactPhone = coalesce(nullif(p.ContactPhone, ''), o.oPhoneNumber),
           Website = coalesce(nullif(p.Website, ''), o.oWebsite), p.FeedbackOn, p.RegisterOn,
           JoinOrganisation = j.oName, CompanyCode = j.oLoginCode, p.Quote, p.QuoteBy
    from   {[SchemaName]}.Public_Pages p
    join   {[SchemaName]}.Organisations o on o.OrganisationsID = p.OrganisationsID
    join   {[SchemaName]}.Organisations j on j.OrganisationsID = @Join
    where  p.Public_PagesID = @PageID
    return 0
END

---------------------------------------------------------------------------------------------- GROUPS
if @inCmd = 'GROUPS' BEGIN
    select GroupName = trim(g.GroupName), g.Intro from {[SchemaName]}.Public_Groups g
    where  g.OrganisationsID = @Org and g.StatusID = @Active and nullif(trim(g.Intro), '') is not null
    return 0
END

---------------------------------------------------------------------------------------------- OFFERS
if @inCmd = 'OFFERS' BEGIN
    select w.PlaybooksID, OfferedBy = o.oName, Name = coalesce(nullif(w.CardTitle, ''), nullif(p.Title, ''), p.ShortName),
           Summary = coalesce(nullif(w.CardSummary, ''), p.Summary), PlaybookKind = isnull(p.PlaybookKind, 'Form'), w.Availability, w.IsFree,
           w.Price, w.Currency, w.DisplayOrder, GroupName = nullif(trim(w.GroupName), ''),
           Questions = (select count(*) from {[SchemaName]}.Playbooks_Questions q where q.PlaybooksID = p.PlaybooksID and q.IsIncluded = 1
                        and isnull(q.QuestionType, 'Choice') not in ('Info', 'Content'))
    from   {[SchemaName]}.Public_Workbooks w
    join   {[SchemaName]}.Playbooks p on p.PlaybooksID = w.PlaybooksID and p.StatusID = @Active
                                      and p.LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Workbook')
    join   {[SchemaName]}.Organisations o on o.OrganisationsID = p.OrganisationsID
    where  w.IsPublic = 1 and w.StatusID = @Active and w.Availability <> 'Closed'
    and    exists (select 1 from {[SchemaName]}.Org_Descendants(p.OrganisationsID) d where d.OrganisationsID = @Join)
    order  by w.DisplayOrder, Name
    return 0
END

set @inEmail = lower(nullif(trim(@inEmail), ''))

---------------------------------------------------------------------------------------------- ACCOUNT
if @inCmd = 'ACCOUNT' BEGIN
    select CompanyCode = o.oLoginCode, LoginAccount = l.LoginAccount
    from   {[SchemaName]}.Users u
    join   {[SchemaName]}.Logins l on l.UsersID = u.UsersID
    join   {[SchemaName]}.Organisations o on o.OrganisationsID = u.OrganisationsID
    where  u.OrganisationsID = @Join and u.uEmailAddress = @inEmail and u.StatusID = @Active
    return 0
END

---------------------------------------------------------------------------------------------- FEEDBACK
if @inCmd = 'FEEDBACK' BEGIN
    if @FbOn = 0 BEGIN raiserror('This page does not take comments.', 16, 1); return 1; END
    set @inMessage = nullif(trim(@inMessage), '')
    if @inMessage is null BEGIN raiserror('Write a comment first.', 16, 1); return 1; END
    if @inEmail is not null and (@inEmail not like '%_@_%._%' or @inEmail like '% %' or @inEmail like '%@%@%')
    BEGIN raiserror('That email address does not look right.', 16, 1); return 1; END
    if (select count(*) from {[SchemaName]}.Public_Feedback where FromAddress = @inFrom and Created > dateadd(hour, -1, @Now)) >= 5
    BEGIN raiserror('Thank you: we have your comments. Please try again later.', 16, 1); return 1; END
    insert into {[SchemaName]}.Public_Feedback (StatusID, OrganisationsID, Name, Email, Message, FromAddress, Created, CreatedBy)
    values (@Active, @Org, left(nullif(trim(@inName), ''), 100), @inEmail, left(@inMessage, 2000), left(@inFrom, 60), @Now, 'Public')
    return 0
END

---------------------------------------------------------------------------------------------- REGISTER
if @RegOn = 0 BEGIN raiserror('This page does not take registrations.', 16, 1); return 1; END
select @inFirstName = nullif(trim(@inFirstName), ''), @inLastName = nullif(trim(@inLastName), '')
if @inFirstName is null or @inLastName is null or @inEmail is null BEGIN raiserror('Give your first name, last name and email address.', 16, 1); return 1; END
if @inEmail not like '%_@_%._%' or @inEmail like '% %' or @inEmail like '%@%@%' or len(@inEmail) > 60
BEGIN raiserror('That email address does not look right.', 16, 1); return 1; END
if isnull(@inConsent, 0) = 0 BEGIN raiserror('Tick the box to agree, so we can keep your answers.', 16, 1); return 1; END
if (select count(*) from {[SchemaName]}.Logins_AuditTrail where Action = 'PublicRegister' and NewValue = @inFrom and [DateTime] > dateadd(hour, -1, @Now)) >= 5
BEGIN raiserror('There have been several registrations from here: please try again later.', 16, 1); return 1; END

select @UserID = u.UsersID, @Account = l.LoginAccount
from   {[SchemaName]}.Users u left join {[SchemaName]}.Logins l on l.UsersID = u.UsersID
where  u.OrganisationsID = @Join and u.uEmailAddress = @inEmail
if @UserID is not null and exists (select 1 from {[SchemaName]}.Logins where UsersID = @UserID and LoginPwdHash is not null)
BEGIN raiserror('You are already registered with this email address: sign in instead.', 16, 1); return 1; END
if @UserID is not null and not exists (select 1 from {[SchemaName]}.Users where UsersID = @UserID and StatusID = @Active)
BEGIN raiserror('This email address cannot be registered here. Please contact us.', 16, 1); return 1; END

BEGIN TRAN
if @UserID is null BEGIN
    -- as Users_Manage ADD (a member: role User), with the standard user ID
    set @UCode = upper(left(@inFirstName, 1) + left(@inLastName, 1))
    while exists (select 1 from {[SchemaName]}.Users where OrganisationsID = @Join and uUserCode = @UCode + case when @n = 1 then '' else cast(@n as varchar(10)) end) set @n += 1
    set @UCode = @UCode + case when @n = 1 then '' else cast(@n as varchar(10)) end
    insert into {[SchemaName]}.Users (StatusID, OrganisationsID, uFirstName, uLastName, uUserCode, uEmailAddress, uFullName, uRoleID,
           uLoginAccount, Notes, Created, CreatedBy)
    values (@Active, @Join, @inFirstName, @inLastName, @UCode, @inEmail, @inFirstName + ' ' + @inLastName,
            {[SchemaName]}.KW('UserRole', 'User'), {[SchemaName]}.GenerateUserID(@Join, @inFirstName, @inLastName, null),
            concat('Registered on the public page ', upper(trim(@inCode)), ' on ', format(@Now, 'd MMM yyyy HH:mm'), '.'), @Now, 'Public')
    select @UserID = UsersID, @Account = uLoginAccount from {[SchemaName]}.Users where OrganisationsID = @Join and uEmailAddress = @inEmail
END
else
    update {[SchemaName]}.Users set uFirstName = @inFirstName, uLastName = @inLastName, uFullName = @inFirstName + ' ' + @inLastName,
           Modified = @Now, ModifiedBy = 'Public'
    where  UsersID = @UserID

if not exists (select 1 from {[SchemaName]}.Logins where UsersID = @UserID) BEGIN
    -- as Logins_Manage CREATE with no password: account set-up proves the email, then they choose one
    select @Account = coalesce(nullif(uLoginAccount, ''), {[SchemaName]}.GenerateUserID(@Join, uFirstName, uLastName, UsersID))
    from   {[SchemaName]}.Users where UsersID = @UserID
    insert into {[SchemaName]}.Logins (StatusID, OrganisationsID, LoginAccount, UsersID, LoginMustChangePwd, Created, CreatedBy)
    values (@Active, @Join, @Account, @UserID, 1, @Now, 'Public')
    update {[SchemaName]}.Users set uLoginAccount = @Account where UsersID = @UserID
END
select @LoginsID = LoginsID, @Account = LoginAccount from {[SchemaName]}.Logins where UsersID = @UserID
insert into {[SchemaName]}.Logins_AuditTrail ([DateTime], Script, UserName, Action, TableName, KeyValue, NewValue)
values (@Now, 'Public_Visit', @Account, 'PublicRegister', 'Logins', @LoginsID, left(@inFrom, 60))
COMMIT

select CompanyCode = o.oLoginCode, LoginAccount = @Account
from   {[SchemaName]}.Organisations o where o.OrganisationsID = @Join
return 0
