-- Code: Procedure  Screen_Instructions_Save  v1.0  Adds or changes a screen's instructions (Portal administrators); every change kept in its history
CREATE OR ALTER PROCEDURE {[SchemaName]}.Screen_Instructions_Save (
        @inScreenKey        varchar(80),
        @inScreenName       nvarchar(150),
        @inLookingAt        nvarchar(2000),
        @inWhatYouCanDo     nvarchar(2000),
        @inNote             nvarchar(2000) = null,  -- why it was changed (optional)
        @inBy               varchar(60) = 'System'
)
as
--[Purpose : the instructions at the top of a screen ("What you are looking at", "What you can do") are kept in
--[          Screen_Instructions, one row per screen, for every organisation. Only a Portal administrator changes them.
--[          Each change goes to the top of the row's Notes_History with the text as it was before, so nothing is lost.
--[1.0              24/11/26    Rab / Claude    Initial release
set nocount on
set xact_abort on
declare @ID nvarchar(20), @OldName nvarchar(150), @OldLook nvarchar(2000), @OldDo nvarchar(2000), @Log nvarchar(2000)
if {[SchemaName]}.Session_IsPortal() = 1 BEGIN
    if isnull(cast(SESSION_CONTEXT(N'{[SchemaName]}.RealRole') as varchar(40)), cast(SESSION_CONTEXT(N'{[SchemaName]}.Role') as varchar(40))) <> 'PortalAdmin'
    BEGIN raiserror('Only a Portal administrator can change the instructions on a screen.', 16, 1); return 1; END
    set @inBy = coalesce(cast(SESSION_CONTEXT(N'{[SchemaName]}.UserID') as varchar(60)), @inBy)
END
set @inScreenKey = trim(@inScreenKey)
if nullif(@inScreenKey, '') is null or nullif(trim(@inScreenName), '') is null BEGIN raiserror('The screen and its name are needed.', 16, 1); return 1; END

select @ID = Screen_InstructionsID, @OldName = ScreenName, @OldLook = LookingAt, @OldDo = WhatYouCanDo
from   {[SchemaName]}.Screen_Instructions where ScreenKey = @inScreenKey
set @inLookingAt = nullif(trim(@inLookingAt), ''); set @inWhatYouCanDo = nullif(trim(@inWhatYouCanDo), '')

BEGIN TRAN
if @ID is null BEGIN
    insert into {[SchemaName]}.Screen_Instructions (StatusID, OrganisationsID, ScreenKey, ScreenName, LookingAt, WhatYouCanDo, Created, CreatedBy)
    values ({[SchemaName]}.KW('RecordState', 'Active'), {[SchemaName]}.GETOrganisationID('GETID', '/System'), @inScreenKey, trim(@inScreenName),
            @inLookingAt, @inWhatYouCanDo, getdate(), @inBy)
    select @ID = Screen_InstructionsID from {[SchemaName]}.Screen_Instructions where ScreenKey = @inScreenKey
    set @Log = N'Instructions added.'
END
ELSE BEGIN
    if isnull(@OldName, '') = trim(@inScreenName) and isnull(@OldLook, '') = isnull(@inLookingAt, '') and isnull(@OldDo, '') = isnull(@inWhatYouCanDo, '')
       and nullif(trim(@inNote), '') is null
    BEGIN ROLLBACK; select * from {[SchemaName]}.Screen_Instructions where Screen_InstructionsID = @ID; return 0; END
    update {[SchemaName]}.Screen_Instructions set ScreenName = trim(@inScreenName), LookingAt = @inLookingAt, WhatYouCanDo = @inWhatYouCanDo,
           Modified = getdate(), ModifiedBy = @inBy
    where  Screen_InstructionsID = @ID
    set @Log = concat(N'Instructions changed. Before:',
                      case when isnull(@OldName, '') <> trim(@inScreenName) then concat(nchar(10), N'Screen name: ', @OldName) end,
                      case when isnull(@OldLook, '') <> isnull(@inLookingAt, '') then concat(nchar(10), N'What you are looking at: ', @OldLook) end,
                      case when isnull(@OldDo, '') <> isnull(@inWhatYouCanDo, '') then concat(nchar(10), N'What you can do: ', @OldDo) end)
    if @Log = N'Instructions changed. Before:' set @Log = null
END
exec {[SchemaName]}.Notes_Log 'Screen_Instructions', @ID, @Log, @inNote, @inBy
COMMIT
select * from {[SchemaName]}.Screen_Instructions where Screen_InstructionsID = @ID
return 0
