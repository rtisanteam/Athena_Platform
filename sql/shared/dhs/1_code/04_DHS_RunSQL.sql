-- Code: Procedure  DHS_RunSQL  v1.0  Data Harvester: runs a SQL statement and logs it
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
CREATE OR ALTER PROCEDURE {[SchemaName]}.[DHS_RunSQL]
	@SQLCmdline		varchar(max),
	@SQLReturnCode	int				output,
	@SQLReturnText	varchar(max)	output
as
--- DataHub Importer of variable column files    
--- Author : R Bassi (27/10/2017)
set nocount on 

if @SQLCmdline='?' BEGIN -- Help requested#
	Print	'Usage of Run SQL routine'


END -- Help requested

--- remove trailling blanks
select 	@SQLCmdline		=rtrim(@SQLCmdline)
		

declare @MsgDate		datetime,
		@MsgSource		varchar(50),
		@MsgLevel		int, 
		@Msgtext		varchar(Max),
		@SQLReturnRows	real

select	@MsgDate=getdate(),		@MsgSource=object_name(@@ProcID), 
		@SQLReturnCode=0,		@SQLReturnText=''


select @MsgLevel=4, @Msgtext='Running SQL ==>'+ @SQLCmdline		
exec {[SchemaName]}.DHS_LogEvent @MsgSource=@MsgSource, @MsgLevel=@MsgLevel, @Msgtext=@Msgtext


--- Run the SQL statement 
BEGIN TRY
	execute (@SQLCmdline)
	select @SQLReturnRows=cast(@@ROWCOUNT as real) 		 
END TRY
BEGIN CATCH
	select @SQLReturnCode=ERROR_NUMBER(),@SQLReturnText=rtrim(ERROR_MESSAGE())
END CATCH


if @SQLReturnCode is null OR @SQLReturnCode<>0 select @MsgLevel=-1 
ELSE select @MsgLevel=4



select @Msgtext='Result SQL ==>'+ @SQLCmdline + ' RC ==>'+ cast(@SQLReturnCode as varchar(5)) + ' RCtext=' + cast(@SQLReturnRows as varchar(10))
exec {[SchemaName]}.DHS_LogEvent @MsgSource=@MsgSource, @MsgLevel=@MsgLevel, @Msgtext=@Msgtext, @MsgRC=@SQLReturnCode, @MsgResult=@SQLReturnRows

return 
