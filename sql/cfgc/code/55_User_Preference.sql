-- Code: Procedure  User_Preference  v1.0  A person sets one of their own portal settings, kept on their user record (e.g. the simple or detailed view)
CREATE OR ALTER PROCEDURE {[SchemaName]}.User_Preference (
        @inCmd          varchar(10),                -- SET
        @inKey          varchar(40),                -- ViewMode
        @inValue        nvarchar(200) = null,       -- ViewMode: Simple | Detailed (none = by role again)
        @inUsersID      nvarchar(20)  = null,       -- outside the portal only (a script): whose
        @inBy           varchar(60)   = 'System'
)
as
--[Purpose : Rab, 4 Dec 2026: people who are not administrators get a simple view of the actions they need to take, and
--[          everyone can choose for themselves (ViewMode Simple | Detailed; by role until they choose: administrators
--[          Detailed, everyone else Simple). Kept on the user record (Users.uViewMode: Rab, "save their preference in one
--[          place"). Only the person's own settings; never while viewing as someone else.
--[1.0              04/12/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @Me nvarchar(20) = case when {[SchemaName]}.Session_IsPortal() = 1 then cast(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') as nvarchar(20)) else @inUsersID end,
        @Org nvarchar(20)
if {[SchemaName]}.Session_IsPortal() = 1 set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
set @inCmd = upper(trim(@inCmd))
if @inCmd <> 'SET' BEGIN raiserror('Use SET.', 16, 1); return 1; END
if @inKey not in ('ViewMode') BEGIN raiserror('Unknown setting %s.', 16, 1, @inKey); return 1; END
if @inKey = 'ViewMode' and @inValue is not null and @inValue not in ('Simple', 'Detailed') BEGIN raiserror('The view is Simple or Detailed.', 16, 1); return 1; END
select @Org = OrganisationsID from {[SchemaName]}.Users where UsersID = @Me
if @Org is null BEGIN raiserror('Please sign in.', 16, 1); return 1; END
declare @SecError varchar(400) = {[SchemaName]}.Session_Check('User_Preference', @inCmd, null, null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if {[SchemaName]}.Session_IsPortal() = 1 and isnull(cast(SESSION_CONTEXT(N'{[SchemaName]}.Persona') as int), 0) = 1
BEGIN raiserror('You are viewing as another person: their settings are theirs to change.', 16, 1); return 1; END
if @inKey = 'ViewMode'
    update {[SchemaName]}.Users set uViewMode = @inValue, Modified = getdate(), ModifiedBy = left(@inBy, 20) where UsersID = @Me
select PrefKey = @inKey, PrefValue = @inValue
return 0
