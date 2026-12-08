-- Code: Procedure  Public_Manage  v1.4  An organisation's public page and the workbooks it offers, set by its administrators
CREATE OR ALTER PROCEDURE {[SchemaName]}.Public_Manage (
        @inCmd          varchar(20),                -- PAGESAVE | OFFERSAVE | GROUPSAVE | FEEDBACKREAD | CODECHECK
        @inOrgID        nvarchar(20)   = null,      -- the organisation (outside the portal; in it, its own or one it may manage)
        @inPlaybookID   nvarchar(20)   = null,      -- OFFERSAVE: the workbook
        @inID           nvarchar(20)   = null,      -- FEEDBACKREAD: the comment
        @inValues       nvarchar(max)  = null,      -- the fields, as JSON (see each command)
        @inBy           varchar(60)    = 'System'
)
as
--[Purpose : Rab, 5 Dec 2026 (docs/public-offer-design.md, phase 1): each organisation can offer a public page.
--[    PAGESAVE      {"PublicCode","IsOn","Title","Welcome","ContactName","ContactEmail","ContactPhone","Website","FeedbackOn",
--[                  "RegisterOn","JoinOrganisationsID","Quote","QuoteBy"}: the address code is 3-20 letters, digits or hyphens, unique in the
--[                  portal (it is also the start of a web address: JERLS.<portal domain>); people who register join this
--[                  organisation or one below it
--[    OFFERSAVE     {"IsPublic","Availability":"Available|ComingSoon|Closed","IsFree","Price","CardTitle","CardSummary",
--[                  "DisplayOrder","GroupName"}: one of the organisation's workbooks, on its page and those of the organisations below it
--[    GROUPSAVE     {"GroupName","Intro"}: what a group of offers is about, shown on the page when a visitor picks it
--[    FEEDBACKREAD  a visitor's comment marked read
--[    CODECHECK     {"PublicCode"}: Problem (empty when the code is free and well formed)
--[1.0              05/12/26    Rab / Claude    Initial release
--[1.1              05/12/26    Rab / Claude    the portal's own page names are kept too (the short address /JERLS)
--[1.2              05/12/26    Rab / Claude    OFFERSAVE: "GroupName", the group it shows in on the page
--[1.3              05/12/26    Rab / Claude    PAGESAVE: "Quote", "QuoteBy"; GROUPSAVE: a group's introduction on the page
--[1.4              06/12/26    Rab / Claude    OFFERSAVE: shown on the page only once it has a description for its card and a group
--[                                             (Rab, 6 Dec 2026: "once you have completed all the required information")
set nocount on
set xact_abort on
declare @Now datetime = getdate(), @Active nvarchar(20) = {[SchemaName]}.KW('RecordState', 'Active'), @Code varchar(40), @Problem nvarchar(300),
        @Join nvarchar(20), @Avail varchar(20), @Price decimal(10,2), @Free bit
if {[SchemaName]}.Session_IsPortal() = 1 BEGIN
    set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
    set @inOrgID = isnull(@inOrgID, cast(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') as nvarchar(20)))
END
set @inCmd = upper(trim(@inCmd))
if @inCmd not in ('PAGESAVE', 'OFFERSAVE', 'GROUPSAVE', 'FEEDBACKREAD', 'CODECHECK') BEGIN raiserror('Unknown command %s.', 16, 1, @inCmd); return 1; END
if @inCmd = 'OFFERSAVE' select @inOrgID = OrganisationsID from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID
if @inCmd = 'FEEDBACKREAD' select @inOrgID = OrganisationsID from {[SchemaName]}.Public_Feedback where Public_FeedbackID = @inID

declare @Sec varchar(400) = {[SchemaName]}.Session_Check('Public_Manage', @inCmd, @inOrgID, null)
if @Sec is not null BEGIN raiserror('%s', 16, 1, @Sec); return 1; END
if @inOrgID is null or not exists (select 1 from {[SchemaName]}.Organisations where OrganisationsID = @inOrgID)
BEGIN raiserror('Organisation not found.', 16, 1); return 1; END

---------------------------------------------------------------------------------------------- the address code
if @inCmd in ('PAGESAVE', 'CODECHECK') BEGIN
    set @Code = upper(trim(json_value(@inValues, '$.PublicCode')))
    set @Problem = case
        when @Code is null or @Code = '' then N'Give the page an address code, e.g. JERLS.'
        when len(@Code) < 3 or len(@Code) > 20 then N'The address code is 3 to 20 characters.'
        when @Code like '%[^A-Z0-9-]%' collate Latin1_General_BIN then N'The address code is letters, digits and hyphens only.'
        when left(@Code, 1) = '-' or right(@Code, 1) = '-' then N'The address code cannot start or end with a hyphen.'
        when @Code in ('WWW', 'API', 'APP', 'ADMIN', 'PORTAL', 'MAIL', 'SUPPORT', 'HELP', 'STATIC', 'ACCOUNT', 'WELCOME', 'LOGIN', 'TEST', 'DEV', 'STAGING', 'STORE', 'LIBRARY', 'ORG', 'JOURNEYS', 'WORKBOOKS', 'ORGANISATIONS', 'FORMS', 'NOT-FOUND')
            then N'That address code is kept for the portal itself: choose another.'
        when exists (select 1 from {[SchemaName]}.Public_Pages where PublicCode = @Code and OrganisationsID <> @inOrgID)
            then N'Another organisation already uses that address code.'
        end
    if @inCmd = 'CODECHECK' BEGIN select Problem = @Problem, PublicCode = @Code; return 0; END
    if @Problem is not null BEGIN raiserror('%s', 16, 1, @Problem); return 1; END
END

---------------------------------------------------------------------------------------------- PAGESAVE
if @inCmd = 'PAGESAVE' BEGIN
    set @Join = nullif(json_value(@inValues, '$.JoinOrganisationsID'), '')
    if @Join = @inOrgID set @Join = null
    if @Join is not null and not exists (select 1 from {[SchemaName]}.Org_Descendants(@inOrgID) d where d.OrganisationsID = @Join)
    BEGIN raiserror('People who register can join this organisation or one below it.', 16, 1); return 1; END
    if nullif(json_value(@inValues, '$.ContactEmail'), '') is not null and json_value(@inValues, '$.ContactEmail') not like '%_@_%._%'
    BEGIN raiserror('The contact email address does not look right.', 16, 1); return 1; END

    if not exists (select 1 from {[SchemaName]}.Public_Pages where OrganisationsID = @inOrgID)
        insert into {[SchemaName]}.Public_Pages (StatusID, OrganisationsID, PublicCode, Created, CreatedBy) values (@Active, @inOrgID, @Code, @Now, left(@inBy, 20))
    update {[SchemaName]}.Public_Pages
    set    PublicCode = @Code,
           IsOn = isnull(try_cast(json_value(@inValues, '$.IsOn') as bit), 0),
           Title = left(nullif(trim(json_value(@inValues, '$.Title')), ''), 120),
           Welcome = nullif(trim(json_value(@inValues, '$.Welcome')), ''),
           ContactName = left(nullif(trim(json_value(@inValues, '$.ContactName')), ''), 100),
           ContactEmail = left(lower(nullif(trim(json_value(@inValues, '$.ContactEmail')), '')), 100),
           ContactPhone = left(nullif(trim(json_value(@inValues, '$.ContactPhone')), ''), 40),
           Website = left(nullif(trim(json_value(@inValues, '$.Website')), ''), 200),
           FeedbackOn = isnull(try_cast(json_value(@inValues, '$.FeedbackOn') as bit), 1),
           RegisterOn = isnull(try_cast(json_value(@inValues, '$.RegisterOn') as bit), 1),
           Quote = left(nullif(trim(json_value(@inValues, '$.Quote')), ''), 400),
           QuoteBy = left(nullif(trim(json_value(@inValues, '$.QuoteBy')), ''), 150),
           JoinOrganisationsID = @Join, StatusID = @Active, Modified = @Now, ModifiedBy = left(@inBy, 20)
    where  OrganisationsID = @inOrgID
    select * from {[SchemaName]}.Public_Pages where OrganisationsID = @inOrgID
    return 0
END

---------------------------------------------------------------------------------------------- OFFERSAVE
if @inCmd = 'OFFERSAVE' BEGIN
    if not exists (select 1 from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID and LevelID = {[SchemaName]}.KW('PlaybookLevel', 'Workbook'))
    BEGIN raiserror('Only a workbook can be offered on the public page.', 16, 1); return 1; END
    set @Avail = isnull(nullif(json_value(@inValues, '$.Availability'), ''), 'Available')
    if @Avail not in ('Available', 'ComingSoon', 'Closed') BEGIN raiserror('Available, Coming soon or Closed.', 16, 1); return 1; END
    set @Free = isnull(try_cast(json_value(@inValues, '$.IsFree') as bit), 1)
    set @Price = case when @Free = 1 then null else try_cast(json_value(@inValues, '$.Price') as decimal(10,2)) end
    if @Price < 0 BEGIN raiserror('The price cannot be below zero.', 16, 1); return 1; END
    -- 1.4: to show on the page it needs what a visitor reads: a description for its card (its own, or the playbook's
    -- summary) and the group it shows in
    if isnull(try_cast(json_value(@inValues, '$.IsPublic') as bit), 0) = 1 BEGIN
        if nullif(trim(json_value(@inValues, '$.CardSummary')), '') is null
           and not exists (select 1 from {[SchemaName]}.Playbooks where PlaybooksID = @inPlaybookID and nullif(trim(Summary), '') is not null)
        BEGIN raiserror('To show it on the public page, write what its card says first.', 16, 1); return 1; END
        if nullif(trim(json_value(@inValues, '$.GroupName')), '') is null
        BEGIN raiserror('To show it on the public page, give it a group first (e.g. Change Blockers).', 16, 1); return 1; END
    END

    if not exists (select 1 from {[SchemaName]}.Public_Workbooks where PlaybooksID = @inPlaybookID)
        insert into {[SchemaName]}.Public_Workbooks (StatusID, OrganisationsID, PlaybooksID, Created, CreatedBy) values (@Active, @inOrgID, @inPlaybookID, @Now, left(@inBy, 20))
    update {[SchemaName]}.Public_Workbooks
    set    IsPublic = isnull(try_cast(json_value(@inValues, '$.IsPublic') as bit), 0), Availability = @Avail, IsFree = @Free, Price = @Price,
           CardTitle = left(nullif(trim(json_value(@inValues, '$.CardTitle')), ''), 120),
           CardSummary = left(nullif(trim(json_value(@inValues, '$.CardSummary')), ''), 2000),
           DisplayOrder = isnull(try_cast(json_value(@inValues, '$.DisplayOrder') as int), 0),
           GroupName = left(nullif(trim(json_value(@inValues, '$.GroupName')), ''), 60),
           StatusID = @Active, Modified = @Now, ModifiedBy = left(@inBy, 20)
    where  PlaybooksID = @inPlaybookID
    exec {[SchemaName]}.Notes_Log 'Playbooks', @inPlaybookID,
         N'Public page settings changed.', null, @inBy
    select * from {[SchemaName]}.Public_Workbooks where PlaybooksID = @inPlaybookID
    return 0
END

---------------------------------------------------------------------------------------------- GROUPSAVE
if @inCmd = 'GROUPSAVE' BEGIN
    declare @G nvarchar(60) = left(nullif(trim(json_value(@inValues, '$.GroupName')), ''), 60)
    if @G is null BEGIN raiserror('Which group?', 16, 1); return 1; END
    if not exists (select 1 from {[SchemaName]}.Public_Groups where OrganisationsID = @inOrgID and GroupName = @G)
        insert into {[SchemaName]}.Public_Groups (StatusID, OrganisationsID, GroupName, Created, CreatedBy) values (@Active, @inOrgID, @G, @Now, left(@inBy, 20))
    update {[SchemaName]}.Public_Groups set Intro = nullif(trim(json_value(@inValues, '$.Intro')), ''), StatusID = @Active, Modified = @Now, ModifiedBy = left(@inBy, 20)
    where  OrganisationsID = @inOrgID and GroupName = @G
    return 0
END

---------------------------------------------------------------------------------------------- FEEDBACKREAD
update {[SchemaName]}.Public_Feedback set ReadDate = isnull(ReadDate, @Now), Modified = @Now, ModifiedBy = left(@inBy, 20) where Public_FeedbackID = @inID
return 0
