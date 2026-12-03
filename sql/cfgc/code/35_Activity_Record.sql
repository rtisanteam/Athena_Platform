-- Code: Procedure  Activity_Record  v1.0  Records an action taken in the portal in the organisation's activity log (who, what, on what, how it ended)
CREATE OR ALTER PROCEDURE {[SchemaName]}.Activity_Record (
        @inProc         sysname,                    -- the procedure the portal ran, e.g. Workbook_Delete
        @inCmd          varchar(40)    = null,      -- its command, e.g. DELETE
        @inTargetID     nvarchar(20)   = null,      -- what it was done to (a PlaybooksID, Data_SetsID, UsersID ...)
        @inOutcome      varchar(10)    = 'Done',    -- Done | Stopped | Refused | Error
        @inMessage      nvarchar(1000) = null,      -- why it stopped, or the error
        @inDetails      nvarchar(2000) = null,      -- the values given, secrets already masked by the portal
        @inPortal       varchar(40)    = null
)
as
--[Purpose : the activity log (Activity_Log, sql/58_activity_log.sql): the portal calls this after every procedure it runs
--[          that changes something (AceDb), whether it was done, stopped, refused or failed. Who, whom they were viewing
--[          as and the organisation come from the session (SESSION_CONTEXT), never from the caller; the description from
--[          Security_Permissions.Notes; the target's name from the record itself, or, when the action deleted it, from its
--[          last copy in the audit archive (Transactions_<table>).
--[          Rab, 1 Dec 2026: "keep an audit history of actions in the org ... so we can track mis-use".
--[1.0              01/12/26    Rab / Claude    Initial release
set nocount on
if object_id('{[SchemaName]}.Activity_Log') is null return 0
declare @Org nvarchar(20) = cast(SESSION_CONTEXT(N'{[SchemaName]}.OrgID') as nvarchar(20)),
        @OrgName nvarchar(200) = cast(SESSION_CONTEXT(N'{[SchemaName]}.OrgName') as nvarchar(200)),
        @AsUsers nvarchar(20) = cast(SESSION_CONTEXT(N'{[SchemaName]}.UsersID') as nvarchar(20)),
        @RealUsers nvarchar(20) = cast(SESSION_CONTEXT(N'{[SchemaName]}.RealUsersID') as nvarchar(20)),
        @Login varchar(60) = cast(coalesce(SESSION_CONTEXT(N'{[SchemaName]}.RealUserID'), SESSION_CONTEXT(N'{[SchemaName]}.UserID')) as varchar(60)),
        @Role varchar(50) = cast(coalesce(SESSION_CONTEXT(N'{[SchemaName]}.RealRole'), SESSION_CONTEXT(N'{[SchemaName]}.Role')) as varchar(50)),
        @Users nvarchar(20), @UserName nvarchar(200), @ViewingAs nvarchar(200), @Desc nvarchar(400), @Name nvarchar(300), @sql nvarchar(max)
set @Users = coalesce(@RealUsers, @AsUsers)
select @UserName = uFullName, @Login = coalesce(@Login, uLoginAccount) from {[SchemaName]}.Users where UsersID = @Users
if @RealUsers is not null and @AsUsers is not null and @RealUsers <> @AsUsers
    select @ViewingAs = concat(uFullName, N' (', uLoginAccount, N')') from {[SchemaName]}.Users where UsersID = @AsUsers
select top 1 @Desc = Notes from {[SchemaName]}.Security_Permissions
where  ProcName = @inProc and Command in (isnull(@inCmd, '*'), '*') order by case when Command = @inCmd then 0 else 1 end

-- the target's name: the first of these tables that holds the ID
if @inTargetID is not null BEGIN
    declare @Look table (Seq int identity, Tbl sysname, Expr nvarchar(400))
    insert @Look (Tbl, Expr) values
        ('Playbooks',            N'coalesce(Title, ShortName)'),
        ('Playbooks_Questions',  N'concat(QuestionNumber, N'' '', left(coalesce(Title, Question), 200))'),
        ('Playbooks_AnswerData', N'coalesce(Prompt, Name, DataKey)'),
        ('Playbooks_Rules',      null),
        ('Data_Sets',            N'coalesce(CheckName, ReportType)'),
        ('Data_Uploads',         N'SourceFileName'),
        ('Users',                N'concat(uFullName, N'' ('', uLoginAccount, N'')'')'),
        ('Organisations',        N'oName'),
        ('Support_Tickets',      null),
        ('Screen_Instructions',  N'ScreenName')
    declare @Tbl sysname, @Expr nvarchar(400), @i int = 1, @max int = (select count(*) from @Look)
    while @i <= @max and @Name is null BEGIN
        select @Tbl = Tbl, @Expr = Expr from @Look where Seq = @i
        if object_id('{[SchemaName]}.' + quotename(@Tbl)) is not null and col_length('{[SchemaName]}.' + quotename(@Tbl), @Tbl + 'ID') is not null BEGIN
            set @sql = concat(N'select top 1 @n = ', isnull(@Expr, quotename(@Tbl + 'ID')), N' from {[SchemaName]}.', quotename(@Tbl), N' where ', quotename(@Tbl + 'ID'), N' = @id')
            BEGIN TRY exec sp_executesql @sql, N'@id nvarchar(20), @n nvarchar(300) output', @inTargetID, @Name output END TRY BEGIN CATCH set @Name = null END CATCH
            if @Name is not null and @Expr is null set @Name = concat(replace(@Tbl, '_', ' '), N' ', @inTargetID)
        END
        -- deleted by the action: its last copy in the audit archive
        if @Name is null and @Expr is not null and object_id('{[SchemaName]}.Transactions_' + @Tbl) is not null BEGIN
            set @sql = concat(N'select top 1 @n = ', @Expr, N' from {[SchemaName]}.', quotename('Transactions_' + @Tbl), N' where ', quotename(@Tbl + 'ID'), N' = @id order by ActionDate desc')
            BEGIN TRY exec sp_executesql @sql, N'@id nvarchar(20), @n nvarchar(300) output', @inTargetID, @Name output END TRY BEGIN CATCH set @Name = null END CATCH
        END
        set @i += 1
    END
END

insert into {[SchemaName]}.Activity_Log (OrganisationsID, OrgName, UsersID, UserID, UserName, Role, ViewingAs, ProcName, Command, Description,
       TargetID, TargetName, Outcome, Message, Details, Portal)
values (@Org, @OrgName, @Users, @Login, @UserName, @Role, @ViewingAs, @inProc, nullif(upper(trim(@inCmd)), ''), @Desc,
        @inTargetID, left(@Name, 300), isnull(nullif(@inOutcome, ''), 'Done'), left(@inMessage, 1000), left(@inDetails, 2000), @inPortal)
return 0
