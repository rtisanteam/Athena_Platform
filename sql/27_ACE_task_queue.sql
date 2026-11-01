/*  AthenaCE - task queue: background and scheduled work that never slows down the user.

    Tables (settings and queue; no MasterTriggers - the queue is updated constantly by the worker):
      ACE.TaskQ_Types      TaskType -> ProcName (ACE.<proc> taking @inTaskQID bigint), MaxAttempts, RetryMinutes, Enabled
      ACE.TaskQ_Schedules  recurring work: ScheduleName, TaskType, Payload, EveryMinutes, NextRun, Enabled
      ACE.TaskQ            the queue: TaskType, OrganisationsID, Payload (JSON), Priority (1 = first), RunAfter,
                           tqStatus Queued / Running / Done / Failed / Cancelled, Attempts, LastError, Result
    Procedures:
      ACE.TaskQ_Request    queue a task (portal: Security_Permissions row 'TaskQ_Request' + the task type)
      ACE.TaskQ_Cancel     cancel a queued task (portal: Org Admin of the task's organisation)
      ACE.TaskQ_Manager    the worker: queues due schedules, then claims and runs tasks one at a time
                           (READPAST locking, so several workers can run side by side), retrying failures after
                           RetryMinutes x attempt until MaxAttempts. Never runs from the portal.
                           EXEC ACE.TaskQ_Manager @inMaxTasks = 50, @inMaxSeconds = 50
      ACE.Task_SessionPurge, ACE.Task_TaskQPurge   housekeeping tasks (scheduled daily)
    Session_PurgeIfDue (v1.1) now only queues a SessionPurge task when one is due - sign-in does no purge work.
    Settings: Security / TaskQRetentionDays (30) - finished tasks older than this are deleted by TaskQPurge.
    Views: ACE.TaskQ_View, ACE.Portal_TaskQ (the session's organisation only).
    Running the worker: worker\taskq_worker.ps1 (Windows Task Scheduler, every minute) or the portal's background service
    using a connection whose Application Name is NOT 'AthenaCE Portal'.
    Safe to re-run.
*/
SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

IF OBJECT_ID('ACE.TaskQ_Types') IS NULL
CREATE TABLE ACE.TaskQ_Types (
    TaskType        varchar(50)   NOT NULL CONSTRAINT PK_TaskQ_Types PRIMARY KEY,
    ProcName        sysname       NOT NULL,
    Description     varchar(200)  NULL,
    MaxAttempts     int           NOT NULL CONSTRAINT DF_TaskQ_Types_MaxAttempts DEFAULT 3,
    RetryMinutes    int           NOT NULL CONSTRAINT DF_TaskQ_Types_Retry       DEFAULT 5,
    Enabled         bit           NOT NULL CONSTRAINT DF_TaskQ_Types_Enabled     DEFAULT 1
);

IF OBJECT_ID('ACE.TaskQ') IS NULL
CREATE TABLE ACE.TaskQ (
    ID              bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_TaskQ PRIMARY KEY,
    TaskType        varchar(50)   NOT NULL,
    OrganisationsID nvarchar(20)  NULL,
    Payload         nvarchar(max) NULL,
    Priority        int           NOT NULL CONSTRAINT DF_TaskQ_Priority DEFAULT 5,
    RunAfter        datetime      NOT NULL,
    tqStatus        varchar(20)   NOT NULL CONSTRAINT CK_TaskQ_Status CHECK (tqStatus IN ('Queued','Running','Done','Failed','Cancelled')),
    Attempts        int           NOT NULL CONSTRAINT DF_TaskQ_Attempts DEFAULT 0,
    ScheduleName    varchar(50)   NULL,
    RequestedBy     varchar(60)   NULL,
    Requested       datetime      NOT NULL,
    Started         datetime      NULL,
    Finished        datetime      NULL,
    Worker          varchar(100)  NULL,
    LastError       nvarchar(2000) NULL,
    Result          nvarchar(max) NULL
);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID('ACE.TaskQ') AND name = 'IX_TaskQ_Next')
    CREATE INDEX IX_TaskQ_Next ON ACE.TaskQ (tqStatus, Priority, RunAfter) INCLUDE (TaskType);

IF OBJECT_ID('ACE.TaskQ_Schedules') IS NULL
CREATE TABLE ACE.TaskQ_Schedules (
    ScheduleName    varchar(50)   NOT NULL CONSTRAINT PK_TaskQ_Schedules PRIMARY KEY,
    TaskType        varchar(50)   NOT NULL,
    Payload         nvarchar(max) NULL,
    EveryMinutes    int           NOT NULL,
    NextRun         datetime      NOT NULL,
    Enabled         bit           NOT NULL CONSTRAINT DF_TaskQ_Schedules_Enabled DEFAULT 1,
    LastQueued      datetime      NULL
);
GO

DECLARE @SysOrg varchar(20) = ACE.GETOrganisationID('GETID', '/System'),
        @Active varchar(20) = ACE.GETKeywordID('GETID', '/System', 'RecordState', 'Active');
INSERT INTO ACE.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, kSelectedValue, Created, CreatedBy)
SELECT @SysOrg, @Active, 'ACE.TaskQ', 'Security', 'TaskQRetentionDays', 'Days to keep finished tasks before deleting', 6, 30, GETDATE(), 'System'
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Keywords WHERE OrganisationsID = @SysOrg AND kCategoryName = 'Security' AND kName = 'TaskQRetentionDays');

MERGE ACE.TaskQ_Types AS t
USING (VALUES ('SessionPurge', 'Task_SessionPurge', 'Close abandoned sessions and delete old ended ones', 3, 15),
              ('TaskQPurge',   'Task_TaskQPurge',   'Delete finished tasks older than TaskQRetentionDays', 3, 15)) AS s (TaskType, ProcName, Description, MaxAttempts, RetryMinutes)
ON t.TaskType = s.TaskType
WHEN NOT MATCHED THEN INSERT (TaskType, ProcName, Description, MaxAttempts, RetryMinutes) VALUES (s.TaskType, s.ProcName, s.Description, s.MaxAttempts, s.RetryMinutes);

MERGE ACE.TaskQ_Schedules AS t
USING (VALUES ('Daily session purge', 'SessionPurge', 1440, CAST(CAST(GETDATE() AS date) AS datetime) + CAST('02:00' AS datetime)),
              ('Daily task purge',    'TaskQPurge',   1440, CAST(CAST(GETDATE() AS date) AS datetime) + CAST('02:15' AS datetime))) AS s (ScheduleName, TaskType, EveryMinutes, NextRun)
ON t.ScheduleName = s.ScheduleName
WHEN NOT MATCHED THEN INSERT (ScheduleName, TaskType, EveryMinutes, NextRun) VALUES (s.ScheduleName, s.TaskType, s.EveryMinutes, s.NextRun);

MERGE ACE.Security_Permissions AS t
USING (VALUES ('TaskQ_Request', 'SessionPurge', 'PortalAdmin', 'run housekeeping now'),
              ('TaskQ_Request', 'TaskQPurge',   'PortalAdmin', 'run housekeeping now'),
              ('TaskQ_Request', '*',            'Deny',        'other task types are queued by the procedures that need them'),
              ('TaskQ_Cancel',  '*',            'OrgAdmin',    'cancel a queued task in the organisation'),
              ('TaskQ_Manager', '*',            'Deny',        'the worker runs outside the portal')) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'System');
GO

---------------------------------------------------------------------------------------------- request / cancel
CREATE OR ALTER PROCEDURE ACE.TaskQ_Request (
        @inTaskType     varchar(50),
        @inOrg          varchar(81)   = null,   -- organisation the task is for (code, ID or '/Name'); NULL = system-wide
        @inPayload      nvarchar(max) = null,   -- JSON
        @inRunAfter     datetime      = null,   -- schedule for later; default now
        @inPriority     int           = 5,      -- 1 = most urgent
        @inBy           varchar(60)   = 'System'
)
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @SecError varchar(400) = ACE.Session_Check('TaskQ_Request', @inTaskType, ACE.Session_OrgOf('Org', @inOrg), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = ACE.Session_UserID()

declare @OrgID nvarchar(20) = ACE.GETOrganisationID('GETID', @inOrg), @ID bigint
if not exists (select 1 from ACE.TaskQ_Types where TaskType = @inTaskType and Enabled = 1) BEGIN
    raiserror('Task type %s is unknown or disabled.', 16, 1, @inTaskType); return 1;
END
if @inOrg is not null and @OrgID is null BEGIN raiserror('Organisation %s not found.', 16, 1, @inOrg); return 1; END
if @inPayload is not null and isjson(@inPayload) = 0 BEGIN raiserror('@inPayload must be JSON.', 16, 1); return 1; END

insert into ACE.TaskQ (TaskType, OrganisationsID, Payload, Priority, RunAfter, tqStatus, RequestedBy, Requested)
values (@inTaskType, @OrgID, @inPayload, isnull(@inPriority, 5), isnull(@inRunAfter, getdate()), 'Queued', @inBy, getdate())
set @ID = scope_identity()

select TaskQID = @ID, TaskType = @inTaskType, Status = 'Queued', RunAfter = isnull(@inRunAfter, getdate())
return 0
GO

CREATE OR ALTER PROCEDURE ACE.TaskQ_Cancel (@inTaskQID bigint, @inBy varchar(60) = 'System')
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
declare @SecError varchar(400) = ACE.Session_Check('TaskQ_Cancel', '*', (select OrganisationsID from ACE.TaskQ where ID = @inTaskQID), null)
if @SecError is not null BEGIN raiserror('%s', 16, 1, @SecError); return 1; END
if ACE.Session_IsPortal() = 1 set @inBy = ACE.Session_UserID()

update ACE.TaskQ set tqStatus = 'Cancelled', Finished = getdate(), LastError = concat('Cancelled by ', @inBy)
where  ID = @inTaskQID and tqStatus = 'Queued'
if @@rowcount = 0 BEGIN raiserror('Task %I64d is not queued (it may be running or finished).', 16, 1, @inTaskQID); return 1; END
select TaskQID = @inTaskQID, Status = 'Cancelled'
return 0
GO

---------------------------------------------------------------------------------------------- the worker
CREATE OR ALTER PROCEDURE ACE.TaskQ_Manager (
        @inMaxTasks     int          = 50,      -- stop after this many tasks
        @inMaxSeconds   int          = 50,      -- or after this long (run it every minute)
        @inWorker       varchar(100) = null     -- name recorded on the tasks it runs
)
as
--[Purpose : queue due schedules, then claim and run queued tasks. Each task runs its TaskQ_Types procedure with
--[          @inTaskQID; an error marks it for retry (RetryMinutes x attempt) or Failed after MaxAttempts.
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort off
if ACE.Session_IsPortal() = 1 BEGIN raiserror('The task worker does not run from the portal.', 16, 1); return 1; END

declare @Start datetime = getdate(), @Done int = 0, @Failed int = 0, @ID bigint, @Proc sysname, @Type varchar(50),
        @Max int, @Retry int, @Attempts int, @sql nvarchar(400), @err nvarchar(2000)
set @inWorker = coalesce(@inWorker, concat(host_name(), ' / ', app_name()))

-- 1. schedules that are due (one waiting instance per schedule)
insert into ACE.TaskQ (TaskType, Payload, Priority, RunAfter, tqStatus, ScheduleName, RequestedBy, Requested)
select  s.TaskType, s.Payload, 8, getdate(), 'Queued', s.ScheduleName, 'Schedule', getdate()
from    ACE.TaskQ_Schedules s
where   s.Enabled = 1 and s.NextRun <= getdate()
and     not exists (select 1 from ACE.TaskQ q where q.ScheduleName = s.ScheduleName and q.tqStatus in ('Queued', 'Running'))

update  ACE.TaskQ_Schedules
set     LastQueued = getdate(),
        NextRun    = dateadd(minute, EveryMinutes * (datediff(minute, NextRun, getdate()) / EveryMinutes + 1), NextRun)
where   Enabled = 1 and NextRun <= getdate()

-- 2. claim and run tasks
while @Done + @Failed < @inMaxTasks and datediff(second, @Start, getdate()) < @inMaxSeconds BEGIN
    set @ID = null
    ;with nxt as (
        select top (1) q.*
        from   ACE.TaskQ q with (rowlock, readpast, updlock)
        join   ACE.TaskQ_Types t on t.TaskType = q.TaskType and t.Enabled = 1
        where  q.tqStatus = 'Queued' and q.RunAfter <= getdate()
        order  by q.Priority, q.RunAfter, q.ID
    )
    update nxt set tqStatus = 'Running', Started = getdate(), Attempts = Attempts + 1, Worker = @inWorker, @ID = ID, @Type = TaskType

    if @ID is null break

    select @Proc = ProcName, @Max = MaxAttempts, @Retry = RetryMinutes from ACE.TaskQ_Types where TaskType = @Type
    select @Attempts = Attempts from ACE.TaskQ where ID = @ID
    set @sql = N'EXEC ACE.' + quotename(@Proc) + N' @inTaskQID = @id'

    BEGIN TRY
        exec sp_executesql @sql, N'@id bigint', @id = @ID
        update ACE.TaskQ set tqStatus = 'Done', Finished = getdate(), LastError = null where ID = @ID and tqStatus = 'Running'
        set @Done += 1
    END TRY
    BEGIN CATCH
        set @err = left(concat(error_message(), ' (', error_procedure(), ' line ', error_line(), ')'), 2000)
        if xact_state() <> 0 rollback
        update  ACE.TaskQ
        set     tqStatus  = case when @Attempts >= @Max then 'Failed' else 'Queued' end,
                RunAfter  = case when @Attempts >= @Max then RunAfter else dateadd(minute, @Retry * @Attempts, getdate()) end,
                Finished  = case when @Attempts >= @Max then getdate() end,
                LastError = @err
        where   ID = @ID
        set @Failed += 1
    END CATCH
END

select  Worker = @inWorker, TasksDone = @Done, TasksFailedOrRetrying = @Failed,
        StillQueued = (select count(*) from ACE.TaskQ where tqStatus = 'Queued'),
        Seconds = datediff(second, @Start, getdate())
return 0
GO

---------------------------------------------------------------------------------------------- housekeeping tasks
CREATE OR ALTER PROCEDURE ACE.Task_SessionPurge (@inTaskQID bigint)
as
set nocount on
exec ACE.Session_Purge @inQuiet = 1
update ACE.TaskQ set Result = (select top 1 NewValue from ACE.Logins_AuditTrail where Action = 'SessionPurge' order by ID desc) where ID = @inTaskQID
return 0
GO

CREATE OR ALTER PROCEDURE ACE.Task_TaskQPurge (@inTaskQID bigint)
as
set nocount on
declare @Days int, @Deleted int = 0, @Batch int = 1
select  @Days = isnull(cast(kSelectedValue as int), 30) from ACE.Keywords
where   OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'TaskQRetentionDays'
set @Days = isnull(@Days, 30)
while @Batch > 0 BEGIN
    delete top (5000) from ACE.TaskQ where tqStatus in ('Done', 'Cancelled', 'Failed') and Finished < dateadd(day, -@Days, getdate())
    set @Batch = @@rowcount
    set @Deleted += @Batch
END
update ACE.TaskQ set Result = concat('Deleted ', @Deleted, ' finished task(s) older than ', @Days, ' days') where ID = @inTaskQID
return 0
GO

-- sign-in no longer purges: it only queues the purge when one is due
CREATE OR ALTER PROCEDURE ACE.Session_PurgeIfDue
as
--[ChangeLog
--[1.0              01/11/26    Rab / Claude    Initial release
--[1.1              01/11/26    Rab / Claude    queues a SessionPurge task instead of running the purge
set nocount on
declare @Hours int, @Last datetime
select  @Hours = isnull(cast(kSelectedValue as int), 24) from ACE.Keywords
where   OrganisationsID = ACE.GETOrganisationID('GETID', '/System') and kCategoryName = 'Security' and kName = 'SessionPurgeHours'
select  @Last = max([DateTime]) from ACE.Logins_AuditTrail where Action = 'SessionPurge'
if (@Last is null or dateadd(hour, isnull(@Hours, 24), @Last) <= getdate())
   and not exists (select 1 from ACE.TaskQ where TaskType = 'SessionPurge' and tqStatus in ('Queued', 'Running'))
    insert into ACE.TaskQ (TaskType, Priority, RunAfter, tqStatus, RequestedBy, Requested)
    values ('SessionPurge', 8, getdate(), 'Queued', 'Session_Login', getdate())
return 0
GO

---------------------------------------------------------------------------------------------- views
CREATE OR ALTER VIEW ACE.TaskQ_View
as
select      TaskQID         =   q.ID,
            q.TaskType,
            t.Description,
            Organisation    =   o.oName,
            q.OrganisationsID,
            Status          =   q.tqStatus,
            q.Priority,
            q.RunAfter,
            q.Attempts,
            MaxAttempts     =   t.MaxAttempts,
            q.ScheduleName,
            q.RequestedBy,
            q.Requested,
            q.Started,
            q.Finished,
            WaitSeconds     =   datediff(second, q.Requested, coalesce(q.Started, getdate())),
            RunSeconds      =   datediff(second, q.Started, q.Finished),
            q.Worker,
            q.LastError,
            q.Result,
            q.Payload
from        ACE.TaskQ           q
left join   ACE.TaskQ_Types     t   on  t.TaskType = q.TaskType
left join   ACE.Organisations   o   on  o.OrganisationsID = q.OrganisationsID
GO

CREATE OR ALTER VIEW ACE.Portal_TaskQ
as
select * from ACE.TaskQ_View where OrganisationsID = CAST(SESSION_CONTEXT(N'ACE.OrgID') AS nvarchar(20))
GO
