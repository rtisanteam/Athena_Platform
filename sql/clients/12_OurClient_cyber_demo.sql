/*  Demo: TF-DemoClient works through the Cyber Essentials Readiness Check (portal release 6.11.1.002)

    - copies the AthenaCE "Cyber Essentials Readiness Check" playbook into TF-DemoClient's collections
      (title "charity therapy services", shown as "TF-DemoClient (charity therapy services)")
    - starts the workbook "Cyber Essentials Readiness 2026" (1 Nov - 31 Dec 2026)
    - answers 17 of the 22 questions with a realistic mix of met, partly met and not met, leaving 5 unanswered,
      so the operational report and the executive summary have something to show
    All people and answers are fictional. Safe to run again: existing answers are left alone.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Lib nvarchar(20) = (SELECT Playbooks_LibraryID FROM ACE.Playbooks_Library
                             WHERE OrganisationsID = ACE.GETOrganisationID('GETID', '/AthenaCE') AND pbName = 'Cyber Essentials Readiness Check' AND pbVersion = '1.0'),
        @Org nvarchar(20) = ACE.GETOrganisationID('GETID', '/TF-DemoClient'),
        @Col nvarchar(20), @WB nvarchar(20), @WBName varchar(60) = 'Cyber Essentials Readiness 2026';
IF @Lib IS NULL BEGIN RAISERROR('Run 37_ACE_load_cyber_essentials_playbook.sql first.', 16, 1); RETURN; END

DECLARE @C8 TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max), c6 nvarchar(max), c7 nvarchar(max), c8 nvarchar(max));

SELECT @Col = Playbooks_CollectionID FROM ACE.Playbooks_Collection WHERE OrganisationsID = @Org AND Playbooks_LibraryID = @Lib AND pbRetired IS NULL;
IF @Col IS NULL BEGIN
    INSERT @C8 EXEC ACE.Playbooks_Library_Catalog_Manage 'CopyL2C', @Lib, '/TF-DemoClient', @inTitle = 'charity therapy services';
    SELECT @Col = Playbooks_CollectionID FROM ACE.Playbooks_Collection WHERE OrganisationsID = @Org AND Playbooks_LibraryID = @Lib AND pbRetired IS NULL;
    PRINT 'Cyber Essentials Readiness Check copied into TF-DemoClient''s collections.';
END

SELECT @WB = WorkbooksID FROM ACE.Workbooks WHERE PlayBooks_CollectionID = @Col AND WorkBookName = @WBName;
IF @WB IS NULL BEGIN
    DELETE @C8;
    INSERT @C8 EXEC ACE.Playbooks_Library_Catalog_Manage 'CopyC2W', @Col, @WBName, @inStartDate = '2026-11-01', @inDueDate = '2026-12-31';
    SELECT @WB = WorkbooksID FROM ACE.Workbooks WHERE PlayBooks_CollectionID = @Col AND WorkBookName = @WBName;
    PRINT CONCAT('Workbook "', @WBName, '" created.');
END

---------------------------------------------------------------------------------------------- sample answers
DECLARE @A TABLE (Ref varchar(10), Kind varchar(10), Answer varchar(400), Num decimal(18,2), FileName varchar(260), Comment varchar(400), AnsweredBy varchar(60));
INSERT @A VALUES
('1.1',   'Choice',   'Yes',                          null, null, null,                                                          'torgadmin'),
('1.2',   'Choice',   'Ad hoc spending only',         null, null, 'Security costs come out of the general IT budget when needed.', 'kfinancemanager'),
('1.3',   'Number',   null,                            200, null, 'Last discussed at the spring away day.',                       'torgadmin'),
('2.1',   'Choice',   'Fully implemented',            null, null, 'Office firewall plus Windows firewall on all laptops.',                                                          'ritmanager'),
('2.2',   'Choice',   'No',                           null, null, null,                                                          'litsupport'),
('2.3',   'Number',   null,                              1, null, 'Old remote-desktop rule for the previous IT supplier.',        'litsupport'),
('3.2',   'Choice',   'Yes',                          null, null, null,                                                          'litsupport'),
('3.3.a', 'Number',   null,                             10, null, null,                                                          'litsupport'),
('4.1',   'Document', 'Provided',                     null, 'TF-DemoClient Password Policy v2.pdf', null,                            'mcomplianceofficer'),
('4.1.a', 'Choice',   'Every 90 days or more often',  null, null, 'Set years ago; we have not reviewed it against NCSC advice.', 'mcomplianceofficer'),
('4.1.b', 'Number',   null,                            120, null, 'Accounts are reviewed at the quarterly IT check.',            'ritmanager'),
('4.1.c', 'Number',   null,                             12, null, null,                                                          'mcomplianceofficer'),
('4.2',   'Choice',   'Partially implemented',        null, null, 'On for email; not yet on the finance system or remote access.', 'mcomplianceofficer'),
('4.3',   'Choice',   'Within a week',                null, null, 'HR emails IT, but notice sometimes arrives after the last day.', 'aofficemanager'),
('5.1',   'Choice',   'Fully implemented',            null, null, 'Microsoft Defender on all devices, managed centrally.',                                                          'ritmanager'),
('6.1',   'Number',   null,                             45, null, 'Updates are installed in the monthly maintenance window.',   'litsupport'),
('7.1',   'Choice',   'Most staff (over 75%)',        null, null, 'Two new starters have not done the course yet.',             'aofficemanager');
-- left unanswered: 3.1, 3.3 (device build document), 4.4, 6.2, 7.2

DECLARE @Ref varchar(10), @Kind varchar(10), @Answer varchar(400), @Num decimal(18,2), @File varchar(260), @Comment varchar(400), @By varchar(60),
        @Aid nvarchar(20), @Added int = 0;
DECLARE @R TABLE (c1 nvarchar(max), c2 nvarchar(max), c3 nvarchar(max), c4 nvarchar(max), c5 nvarchar(max));
DECLARE ac CURSOR LOCAL FAST_FORWARD FOR SELECT Ref, Kind, Answer, Num, FileName, Comment, AnsweredBy FROM @A;
OPEN ac; FETCH NEXT FROM ac INTO @Ref, @Kind, @Answer, @Num, @File, @Comment, @By;
WHILE @@FETCH_STATUS = 0 BEGIN
    SELECT @Aid = Workbooks_AssignmentsID FROM ACE.Workbooks_Assignments
    WHERE  WorkbooksID = @WB AND pbqQReference = @Ref AND PlayBooks_Collection_Questions_ResponsesID IS NULL;
    IF @@ROWCOUNT > 0 BEGIN
        IF @Kind = 'Choice'
            EXEC ACE.Workbooks_Answer_Manage 'ANSWER', @inAssignmentID = @Aid, @inWorkbookID = @WB, @inResponse = @Answer,
                                             @inComment = @Comment, @inAnsweredBy = @By;
        ELSE IF @Kind = 'Number' BEGIN
            DELETE @R;
            INSERT @R EXEC ACE.Workbooks_Answer_Value 'NUMBER', @Aid, @inNumber = @Num, @inComment = @Comment, @inBy = @By;
        END
        ELSE BEGIN
            DELETE @R;
            INSERT @R EXEC ACE.Workbooks_Answer_Value 'DOCUMENT', @Aid, @inFileName = @File,
                                                     @inStoragePath = 'demo/TF-DemoClient/TF-DemoClient Password Policy v2.pdf', @inDocumentStatus = @Answer, @inBy = @By;
        END
        SET @Added += 1;
    END
    SET @Aid = NULL;
    FETCH NEXT FROM ac INTO @Ref, @Kind, @Answer, @Num, @File, @Comment, @By;
END
CLOSE ac; DEALLOCATE ac;
PRINT CONCAT('Cyber Essentials sample answers added: ', @Added, '.');

SELECT WorkBookName, Questions, Answered, Met, PartlyMet, NotMet, Missing, HighRisks, CompletePct, AchievedPct
FROM   ACE.Workbooks_Report_Summary_View WHERE WorkbooksID = @WB;
SELECT Category, Questions, Answered, AchievedPct FROM ACE.Workbooks_Category_Score_View WHERE WorkbooksID = @WB ORDER BY CategoryOrder;
GO
