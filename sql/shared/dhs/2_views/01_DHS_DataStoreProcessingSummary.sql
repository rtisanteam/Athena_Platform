-- Code: View  DHS_DataStoreProcessingSummary  v1.0  Data Harvester: what each data set processing run did
-- Taken from the CFG schema's Data Harvester (28 Nov 2026), written for any schema ({[SchemaName]}), so Athena-CE runs the same engine.
--select * from DHS_LogDataProcessing
CREATE OR ALTER VIEW {[SchemaName]}.[DHS_DataStoreProcessingSummary]
as 
select	s.ProcessDate,			s.ReportOwner, s.ReportType,	res1.SourceFileName,
		s.SourcePeriodStart,	s.SourcePeriodEnd,	s.ProcessStatus	, res1.PeriodType,	
		res1.PeriodMonth, s.FileRecords, s.FileRawRecords, res1.ProcessCount, 
		isnull(s.comments,'') as 'Comments'


from {[SchemaName]}.DHS_LogDataProcessing s
join 
(	select	max(ProcessDate) as 'ProcessDate', ReportOwner, ReportType, SourcePeriodStart, SourcePeriodEnd, SourceFileName,
			case	
				when DATEDIFF(MONTH,SourcePeriodStart, SourcePeriodEnd) + 1 =1	then 'Monthly'
				when DATEDIFF(MONTH,SourcePeriodStart, SourcePeriodEnd) + 1 >=3	then 'Quartely'
				else '??'
			end as 'PeriodType',
			convert(varchar(6),SourcePeriodStart,112) as 'PeriodMonth',
			count(*) as 'ProcessCount'

	from	{[SchemaName]}.DHS_LogDataProcessing
	group by ReportOwner, ReportType, SourcePeriodStart, SourcePeriodEnd, SourceFileName
) as res1  on		s.ProcessDate		=res1.ProcessDate 
			and		s.ReportOwner		=res1.ReportOwner
			and		s.ReportType		=res1.ReportType
			and		s.SourceFileName	=res1.SourceFileName
			and		s.SourcePeriodStart	=res1.SourcePeriodStart
			and		s.SourcePeriodEnd	=res1.SourcePeriodEnd

--order by s.SourceSupplier, res1.PeriodMonth 