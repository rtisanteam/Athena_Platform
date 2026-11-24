/*  50_ACE_seed_screen_instructions.sql  (Athena-CE restructure; the same text as CFGC 11_CFGC_seed_screen_instructions.sql)

    The first instructions for the new portal's screens (ACE.Screen_Instructions). Adds a screen only when it is not
    there yet, so a Portal administrator's changes in the portal are never overwritten. Safe to run again.
        sqlcmd -S localhost\SQLEXPRESS -d Rtisan_Live -E -C -f 65001 -i 50_ACE_seed_screen_instructions.sql
*/
SET NOCOUNT ON;
DECLARE @S TABLE (K varchar(80), N nvarchar(150), Look nvarchar(2000), CanDo nvarchar(2000));
INSERT @S VALUES
('Library', N'Library',
 N'Your organisation''s playbooks: the ones you wrote, and the ones downloaded from the Store. A playbook is the set of questions, the files they ask for, and the rules that check and work out the data.',
 N'Select a playbook to look through its questions and rules. Administrators: use Actions to create a workbook from it, submit your own playbook to the Store, make a new version, or retire it.'),
('Store', N'Store',
 N'Playbooks offered to the Athena-CE community, with who published them and what they cost. The Store''s own organisation also sees submissions waiting for review.',
 N'Select a playbook to look through it before you take it. Use Actions to download it into your Library. Reviewers: publish a submission, or reject it with a reason.'),
('Workbooks', N'Workbooks',
 N'Your organisation''s playbooks in use. Each workbook keeps the playbook version it was created with, so its results never change underneath you.',
 N'Select a workbook to work in it. A workbook nobody has started yet can move to a newer version of its playbook (Actions).'),
('Playbook.Library.Draft', N'Playbook: your Library, draft',
 N'A playbook in your Library that can still be changed: its questions, what each answer asks for, and the rules for each file (the fields it must hold, the checks on each row, what is worked out, and how the file is scored).',
 N'On Rules, include or exclude rules; Must have fields cannot be excluded. Every change is kept on the Notes tab. When it is ready, use Actions to submit it to the Store or create a workbook from it.'),
('Playbook.Library.ReadOnly', N'Playbook: your Library, read-only',
 N'A playbook in your Library that is submitted, published, retired or downloaded to configure: its questions and rules as they stand.',
 N'Use Actions to create a workbook from it, or make a new version to change it. The Notes tab shows everything done to it.'),
('Playbook.Store', N'Playbook: in the Store',
 N'A playbook in the Store: its questions and rules, as the publisher submitted them. The Store tab shows its submissions and who uses it.',
 N'Use Actions to download it into your Library. Reviewers: look through it, then publish it or reject it with a reason.'),
('Playbook.Workbook', N'Playbook: a workbook',
 N'A workbook: the playbook as it was when the workbook was created, with the rules it uses.',
 N'While nobody has started it you can still include or exclude rules, or move it to a newer version (Actions). Every change is kept on the Notes tab.');

DECLARE @Sys nvarchar(20) = ACE.GETOrganisationID('GETID', '/System'), @Active nvarchar(20) = ACE.KW('RecordState', 'Active');
INSERT INTO ACE.Screen_Instructions (StatusID, OrganisationsID, ScreenKey, ScreenName, LookingAt, WhatYouCanDo, Notes_History, Created, CreatedBy)
SELECT @Active, @Sys, s.K, s.N, s.Look, s.CanDo,
       CONCAT(FORMAT(GETDATE(), 'dd MMM yyyy HH:mm:ss', 'en-GB'), N' ', NCHAR(183), N' Setup', NCHAR(10), N'Instructions added.', NCHAR(10), REPLICATE(N'-', 40), NCHAR(10)),
       GETDATE(), 'Setup'
FROM   @S s
WHERE  NOT EXISTS (SELECT 1 FROM ACE.Screen_Instructions x WHERE x.ScreenKey = s.K);
PRINT CONCAT(@@ROWCOUNT, ' screen(s) added.');
