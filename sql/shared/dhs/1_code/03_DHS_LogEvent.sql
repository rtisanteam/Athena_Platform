-- Code: Procedure  DHS_LogEvent  v1.0  Data Harvester: writes an event to DHS_LogEvents
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
CREATE OR ALTER PROCEDURE {[SchemaName]}.[DHS_LogEvent]
	@MsgSource		varchar(50),
	@MsgLevel		int, 
	@Msgtext		varchar(Max),
	@MsgRC			int					=0,
	@MsgResult		real				=0
as
--- DataHub Importer of variable column files    
--- Author : R Bassi (27/10/2017)

SET DATEFORMAT DMY
SET NOCOUNT ON

declare		@MsgPrintText		varchar(max)
			

if @MsgSource='?' BEGIN -- Help requested#
	Print	'Usage of Event Log routine'
	Print	''
	Print	'DHS_LogEvent	@MsgSource, @MsgLevel, @MsgText, [@MsgRC], [@MsgResults] '
	Print	''
	Print	'		@MsgSource =  Routine thatis issuing the message'
	Print	'		@MsgLevel  =  nn	Number to designate the severity of the error. Standard is 1 Highest Priority (alert) to  nn '
	Print	'							recommended is 1,2,3,4 or 5  Or you can use it to categorse messages in your routine'

END -- Help requested

--- remove trailling blanks
select 	@MsgSource		=rtrim(@MsgSource),
		@Msgtext		=rtrim(@Msgtext)

declare @MsgDate	datetime

select @MsgDate=getdate()

--- Build the SQL statement and run

select @MsgPrintText=	convert(char(20),@MsgDate,120)		+' :'+ 
						cast(@MsgSource as varchar(50))		+' '+ 
						cast(@MsgLevel as varchar(4))		+' ' + 
						cast(@MSGRC as varchar(5))			+' ' + 
						cast(@MSGResult as varchar(10))		+' ' + 
						@Msgtext

insert into {[SchemaName]}.DHS_LogEvents	(MsgDate,		MsgSource,	MsgLevel,	MsgRC,		MsgResult,		MsgText		) 
					values 	(@MsgDate ,	@MsgSource, @MsgLevel,		@MsgRC,		@MsgResult,		@MsgText	)
					
if	@MsgLevel>0 print @MsgPrintText


SET NOCOUNT OFF

