/*  31_CFG_processed_data.sql  (26 Nov 2026: step 5 of the workbook's data, the processed data)

    CFG.Data_Process (sql/cfg/code/40, installed with install-code.ps1) works out the workbook's calculations (the brief's
    "Data calculations": term, term taken, delinquent days, aged debt ...) on a data set's loaded data, into
    CFG.Data_Processed_<owner>_<type>. This script gives the portal its permissions:
        RUN     Write   (the portal runs it after a load when "Process after loading" is ticked, or with Process again)
        STATUS  Any     (what the processed data holds now)
    Safe to run again.
*/
SET NOCOUNT ON;
MERGE CFG.Security_Permissions AS t
USING (VALUES ('Data_Process', 'RUN',    'Write', 'Work out the workbook''s calculations on the loaded data (processed data)'),
              ('Data_Process', 'STATUS', 'Any',   'What the processed data holds now')
) AS s (ProcName, Command, Requirement, Notes)
ON t.ProcName = s.ProcName AND t.Command = s.Command
WHEN MATCHED AND (t.Requirement <> s.Requirement OR ISNULL(t.Notes, '') <> s.Notes)
    THEN UPDATE SET Requirement = s.Requirement, Notes = s.Notes, Modified = GETDATE(), ModifiedBy = 'System'
WHEN NOT MATCHED THEN INSERT (ProcName, Command, Requirement, Notes, Modified, ModifiedBy) VALUES (s.ProcName, s.Command, s.Requirement, s.Notes, GETDATE(), 'System');
SELECT ProcName, Command, Requirement FROM CFG.Security_Permissions WHERE ProcName = 'Data_Process';
