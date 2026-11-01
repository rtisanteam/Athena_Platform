

create procedure ACE.Playbooks_Library_Catalog_Manage ( 
		@inCmd	varchar(20),
		@inParm1	varchar(20) = null
)
as

/*----------  testing code 
	select * from ACE.Playbooks_Library_Catalog
	select * from ACE.Playbooks_Library
	select * from ACE.Playbooks_Library_Questions
	select * from ACE.Playbooks_Library_Questions_Responses
	select * from ACE.Playbooks_Library_Questions_Workflows
	
	delete	ATS_Playbooks_Collection
	delete	ATS_PlayBooks_Collection_Questions
	delete	ATS_PlayBooks_Collection_Questions_Responses
	delete	ATS_PlayBooks_Collection_Questions_Workflows


	select * from ATS_Playbooks_Collection
	select * from ATS_PlayBooks_Collection_Questions
	select * from ATS_PlayBooks_Collection_Questions_Responses
	select * from ATS_PlayBooks_Collection_Questions_Workflows

	
	select * from ATS_Workbooks
	select * from ATS_Workbooks_Assignments

	--------------------------------------------
	exec ACE.Playbooks_Library_Catalog_Manage	'REFRESH'
	
	exec ACE.Playbooks_Library_Catalog_Manage	'CopyL2C',	'TYBKV384585113'	

	exec ACE.Playbooks_Library_Catalog_Manage	'CopyC2W',	'TYBKV464284580'	
*/



declare 	@Cmd						varchar(20),
			@LibraryItemID				varchar(20),
			@QuestionItemID				varchar(20),
			@Item_CollectionID			varchar(20),
			@Item_WorkbookID			varchar(20)

select		@Cmd					=	@inCmd,
			@LibraryItemID			=	@inParm1

---------------------------------------------------------------------------------------------------------------------- REFRESH
if  @Cmd	=	'REFRESH'  BEGIN  ---- Refresh the Library Catalog

	delete ACE.Playbooks_Library_Catalog

	insert into ACE.Playbooks_Library_Catalog 
			(pbCmdID,			pbNewName,			Playbooks_LibraryID,		StatusID,		
			pbname,				pbVersion,			pbDescription,					
			pbQuestionsTotal, 	pbResponsesTotal,	pbCategoriesTotal,				pbWorkflowsTotal
			)
	select	'pbCmdID'				=	cast(null as varchar(20)),
			'pbNewName'				=	trim(pbName) + ' New',
			Playbooks_LibraryID,	
			StatusID,	
			pbName,	
			pbVersion, 
			pbDescription,
			'pbQuestionsTotal'		=	(select count(*)  from ACE.Playbooks_Library_Questions pbq where pb.Playbooks_LibraryID	=	pbq.Playbooks_LibraryID),
			'pbResponsesTotal'		=	cast( 0 as int),
			'pbCategoriesTotal'		=	cast( 0 as int),
			'pbWorkflowsTotal'		=	cast( 0 as int)

	from	ACE.Playbooks_Library pb

END ------Refresh the Library Catalog


---------------------------------------------------------------------------------------------------------------------- CopyL2C
if  @Cmd	=	'CopyL2C'  BEGIN  ----Library to Collection
	
	if @LibraryItemID	is not null	BEGIN --- copy Library to collection
		
		---- ###############Need to check if the item is there with the new name and error if it already exisit ###################################


		delete ACE.Playbooks_Collection
		DBCC CHECKIDENT([ACE.Playbooks_Collection], RESEED, 0)
		--reconfigure

		delete ACE.Playbooks_Collection_Questions
		DBCC CHECKIDENT([ACE.Playbooks_Collection_Questions], RESEED, 0)
		--reconfigure

		------------------------------------------------------------------------ATS_Playbooks_Collection 
		insert into ACE.Playbooks_Collection 
					(
						StatusID,				OrganisationsID,			Playbooks_CollectionID,
						pbName,					pbVersion,					pbDescription,			
						Created,				CreatedBy
					)
		select 			StatusID,				OrganisationsID,			'Playbooks_LibraryID'=@LibraryItemID,
						pbName,					pbVersion,					pbDescription,
						getdate(),					'System'
		from 		ACE.Playbooks_Library
		where		Playbooks_LibraryID		=	@LibraryItemID

		select		@Item_CollectionID	=		Playbooks_CollectionID
		from		ACE.Playbooks_Collection
		where		Playbooks_CollectionID		=	@LibraryItemID

		------------------------------------------------------------------------ATS_Playbooks_Collection_Questions 
		insert into ACE.Playbooks_Collection_Questions 
					(
							StatusID,				Playbooks_LibraryID,			Playbooks_CollectionID,		
							pbqIncludeOnWorkbook,	pbqSection,						pbqSubSection,			pbqQOrder,						
							pbqQNumber,				pbqQuestion,					pbqQuestionDescription,	
							Created,				CreatedBy	
					)

		select 				StatusID,					
							'Playbooks_Library'				=	@LibraryItemID,		
							'Playbooks_CollectionID'		=	@Item_CollectionID,		

							'pbqIncludeOnWorkbook'	=	dbo.ATS_GETKeywordID('GETID','/System', 'PBCollectionCmd', 'Include'),
							pbqSection,				pbqSubSection,				pbqQOrder,					pbqQNumber,
							pbqQuestion,			pbqQuestionDescription,	
							getdate(),						'System'

		from 		ACE.Playbooks_Library_Questions
		where		Playbooks_LibraryID	=	@LibraryItemID


		------------------------------------------------------------------------ATS_PlayBooks_Collection_Questions_Responses 
		insert into ACE.PlayBooks_Collection_Questions_Responses 
					(
							StatusID,				PlayBooks_Collection_QuestionsID,			pbqrOrder,			pbqrResponse,
							pbqrIsRequired,			Created,									CreatedBy
					)
		select 				StatusID,				Playbooks_Library_QuestionsID,			pbqrOrder,			pbqrResponse,
							pbqrIsRequired,			getdate(),									'System'

		from 		ACE.Playbooks_Library_Questions_Responses
		where		Playbooks_Library_QuestionsID in	(	select		Playbooks_Library_QuestionsID 
																from	ACE.Playbooks_Library_Questions 
																where	Playbooks_LibraryID		=	@LibraryItemID
															)

		------------------------------------------------------------------------ATS_PlayBooks_Collection_Questions_Categories 
		insert into ACE.PlayBooks_Collection_Questions_Categories 
					(
							StatusID,			OrganisationsID,			PlayBooks_Collection_QuestionsID,			pbqcCategoryName,
							Created,			CreatedBy	
					)
		select 				StatusID,			OrganisationsID,			Playbooks_Library_QuestionsID,			pbqcCategoryName,
							getdate(),			'System'

		from 		ACE.Playbooks_Library_Questions_Categories
		where		Playbooks_Library_QuestionsID in	(	select		Playbooks_Library_QuestionsID 
																from	ACE.Playbooks_Library_Questions 
																where	Playbooks_LibraryID		=	@LibraryItemID
															)

		------------------------------------------------------------------------ATS_PlayBooks_Collection_Questions_Workflows 
		insert into ACE.PlayBooks_Collection_Questions_Workflows 
					(
							StatusID,				OrganisationsID,			PlayBooks_Collection_QuestionsID,			pbqwResponsible,
							pbqwAccountable,		pbqwCommunicated,			pbqwInformed,
							Created,				CreatedBy
					)
		select 				StatusID,				OrganisationsID,			Playbooks_Library_QuestionsID,			pbqwResponsible,
							pbqwAccountable,		pbqwCommunicated,			pbqwInformed,
							getdate(),				'System'

		from 		ACE.Playbooks_Library_Questions_Workflows
		where		Playbooks_Library_QuestionsID in	(	select		Playbooks_Library_QuestionsID 
																from	ACE.Playbooks_Library_Questions 
																where	Playbooks_LibraryID		=	@LibraryItemID
															)
	END --- copy Libraryto collection


END ----Library to Collection		

---------------------------------------------------------------------------------------------------------------------- CopyC2W
if  @Cmd	=	'CopyC2W'  BEGIN  ----Collection to Workbook

	if @LibraryItemID	is not null	BEGIN --- copy Collection to WorkBook

		---- ###############Need to check if the item is there with the new name and error if it already exisit ###################################


		delete ACE.Workbooks
		DBCC CHECKIDENT([ACE.Workbooks], RESEED, 0)
		--reconfigure

		delete ACE.Workbooks_Assignments
		DBCC CHECKIDENT([ACE.Workbooks_Assignments], RESEED, 0)
		--reconfigure


		insert into ACE.Workbooks	
					(

						StatusID,				OrganisationsID,		Playbooks_LibraryID,		PlayBooks_CollectionID,
						WorkBookName,			pbDescription,		
						AssignedDate,			DueDate,				CompletionDate,
						TotalQuestions,			CompletedQuestions,
				
						Created,				CreatedBy	
					)
		select			StatusID,				OrganisationsID,		Playbooks_CollectionID,		PlayBooks_CollectionID,
						'WorkBookName'			=	'NewName here',
						pbDescription,		
						'AssignedDate'			=	getdate(),			
						'DueDate'				=	cast(null as datetime),
						'CompletionDate'		=	cast(null as datetime),
						'TotalQuestions'		=	cast(0 as int),
						'CompletedQuestions'	=	cast(0 as int),
				
						getdate(),				'System'
		from		ACE.Playbooks_Collection
		where		Playbooks_CollectionID		=		'TYBKV464284580' -----######


		insert into ATS_Workbooks_Assignments	
				(	StatusID,			OrganisationsID,			WorkbooksID,			PlayBooks_Collection_QuestionsID,	
					pbqSection,			pbqSubSection,				pbqQNumber,				pbqQReference,
					pbqQuestion,		pbqQuestionDescription,		
					Fileupload,			MultiAnswer,				ChoiceAnswer,
			
					Created,			CreatedBy
				)
		select	StatusID,				
				'OrganisationsID'		=	'TYBJT512715290',
				'ATS_WorkbooksID'		=	'TYBLG570047460',
				PlayBooks_Collection_QuestionsID,	
				pbqSection,			pbqSubSection,				pbqQNumber,				'pbqQReference'='???',
				pbqQuestion,		pbqQuestionDescription,		
				'Fileupload',		'MultiAnswer',				'ChoiceAnswer',
			
					Created,			CreatedBy
		from		ACE.Playbooks_Collection_Questions
		where		Playbooks_CollectionID		=		'TYBKV464284580'  ----####

	END --- copy Collection to WorkBook


END ----Collection to Workbook



