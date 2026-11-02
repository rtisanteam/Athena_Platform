/*  ACE-DemoClient: Rtisan's demonstration client, kept as an exact copy of the TF-DemoClient demo
    (the same people named after their roles, collections, workbooks, answers and evidence).

    Runs after clients\11 and clients\12 have built TF-DemoClient. The organisation itself is set up by 90_ACE_demo_data.sql.
    Safe to re-run: ACE.Demo_CopyOrganisation only adds what ACE-DemoClient does not have yet.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF ACE.GETOrganisationID('GETID', '/ACE-DemoClient') IS NULL BEGIN RAISERROR('ACE-DemoClient not found - run 90_ACE_demo_data.sql first.', 16, 1); RETURN; END
IF ACE.GETOrganisationID('GETID', '/TF-DemoClient')  IS NULL BEGIN RAISERROR('TF-DemoClient not found - run clients\11 first.', 16, 1); RETURN; END

EXEC ACE.Demo_CopyOrganisation '/TF-DemoClient', '/ACE-DemoClient', @inBy = 'Demo';

SELECT Organisation, FullName, UserID, JobTitle, Role FROM ACE.Users_View WHERE Organisation = 'ACE-DemoClient' ORDER BY FullName;
SELECT WorkBookName, CollectionName = Organisation + ' (' + CollectionTitle + ')', PlaybookName, CompletedQuestions, TotalQuestions
FROM   ACE.Workbooks_View WHERE Organisation = 'ACE-DemoClient' ORDER BY WorkBookName;
GO
