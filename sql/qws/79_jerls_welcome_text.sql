/*  79_jerls_welcome_text.sql  (QwikWins, 5 Dec 2026)

    Rab, 5 Dec 2026, on the JERLS public page: the banner "needs to be creative and about recovery is a process that is
    learned. Maybe add a quote from a thought leader"; and the Change Blockers text "should be on the page when you drop
    down and select change blockers". A first draft of the words, for Rab and John to change on the Organisation record
    (JE-Recovery Learning System > Public page). Needs Public_Pages 1.1 and Public_Groups (sql/77_public_offers.ps1).
    Safe to run again: it sets these words each time.
*/
SET NOCOUNT ON;
DECLARE @RLS nvarchar(20) = (SELECT OrganisationsID FROM QWS.Organisations WHERE oLoginCode = 'QWSJERLS'), @Json nvarchar(max);
IF @RLS IS NULL OR NOT EXISTS (SELECT 1 FROM QWS.Public_Pages WHERE OrganisationsID = @RLS)
BEGIN RAISERROR('The JE-Recovery Learning System has no public page yet (run 78_change_blockers_public.sql first).', 16, 1); RETURN; END

-- the banner: recovery is learned
UPDATE QWS.Public_Pages
SET    Title   = N'Recovery is a process you learn',
       Welcome = CONCAT(N'Recovery is not about doing more, or trying harder. It is about understanding: what drives the way you think, ',
                        N'feel and act, what gets in the way, and what you need in order to make the change you want.', CHAR(10), CHAR(10),
                        N'The JE-Recovery Learning System helps you build that understanding one step at a time, ',
                        N'so that the changes you make are changes that last.'),
       Quote   = N'The curious paradox is that when I accept myself just as I am, then I can change.',
       QuoteBy = N'Carl Rogers, On Becoming a Person (1961)',
       Modified = GETDATE(), ModifiedBy = 'Setup'
WHERE  OrganisationsID = @RLS;

-- the Change Blockers group: its introduction, shown when a visitor picks it
SET @Json = (SELECT GroupName = N'Change Blockers',
                    Intro = CONCAT(N'Change is hard, and it is rarely about willpower. Something gets in the way: we call these Change Blockers.', CHAR(10), CHAR(10),
                                   N'Start with the free Change Blockers diagnostic. It takes about ten minutes, and you will see your own summary ',
                                   N'straight away: where you are strongest, and where to focus first.', CHAR(10), CHAR(10),
                                   N'A module for each of the 15 Change Blockers is coming soon.')
             FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
EXEC QWS.Public_Manage 'GROUPSAVE', @inOrgID = @RLS, @inValues = @Json, @inBy = 'Setup';

SELECT CONCAT('PAGE|', Title, '|', QuoteBy) FROM QWS.Public_Pages WHERE OrganisationsID = @RLS;
SELECT CONCAT('GROUP|', GroupName, '|', LEFT(Intro, 60)) FROM QWS.Public_Groups WHERE OrganisationsID = @RLS;
