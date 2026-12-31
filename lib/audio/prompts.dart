/// What the voice guide says for each prompt, written in English.
///
/// Each phrase is translated through docs/translations.csv like the rest of
/// the app: tool/translations.dart finds them by `spoken(`. The guide speaks
/// the translation when the phone has a voice for that language, otherwise
/// this English text (see VoiceGuide.say).
String spoken(String english) => english;

final spokenPrompts = <String, String>{
  // Welcome, sign-in, home, pay
  'welcome': spoken('Welcome to Nsimbi Impact. Sign in, or tap Sign Up to create an account.'),
  'login_username': spoken('Enter your email, phone number or username.'),
  'login_password': spoken('Enter your password.'),
  'services': spoken('Here you can apply for a loan, pay your loan, keep your books and check your credit score.'),
  'loan_payment': spoken('To pay your loan, enter the amount, choose how you paid and attach a photo of your payment slip.'),

  // Consent
  'consent_info': spoken(
    'I agree to provide my personal information to this application, including but not limited to my name, email, phone number, and other required details, for the purpose of creating and managing my account. I understand that my data will be stored securely and used in accordance with the Privacy Policy of this application.',
  ),
  'consent_collect': spoken(
    'We collect your personal and business information, transaction and financial records, credit history and payment behavior, and photos of you, your National ID and your business.',
  ),
  'consent_checkbox': spoken('Tick the box to agree before you continue.'),
  'consent_agree': spoken('Thank you. Now fill in the form to create your account.'),
  'consent_cancel': spoken('You cancelled. You can sign up again at any time.'),

  // Sign-up form
  'register': spoken('Fill in this form to create your account.'),
  'fname': spoken('Enter your first name.'),
  'lname': spoken('Enter your last name.'),
  'username': spoken('Choose a username. You can sign in with it.'),
  'gender': spoken('Choose your gender.'),
  'dob': spoken('Choose your date of birth.'),
  'phone': spoken('Enter your phone number.'),
  'email': spoken('Enter your email address. This is optional.'),
  'business_name': spoken('What is your Business Name?'),
  'business_type': spoken('Choose your business sector.'),
  'location': spoken('In which village or town is your business?'),
  'district': spoken('Choose your district.'),
  'business_period': spoken('How long has the business run?'),
  'amount_last': spoken('How much money did you make last week?'),
  'amount_this': spoken('How much money did you make this week?'),
  'nok_name': spoken('Enter the name of your next of kin.'),
  'nok_tel': spoken('Enter the phone number of your next of kin.'),
  'nok_rel': spoken('How is your next of kin related to you?'),
  'nin': spoken('Enter your National ID Number, as it is on your National ID.'),
  'image_url': spoken('Take a photo of your face.'),
  'id_front': spoken('Take a photo of the front of your National ID.'),
  'id_back': spoken('Take a photo of the back of your National ID.'),
  'business_front': spoken('Take a photo of yourself in front of your business.'),
  'business_inside': spoken('Take a photo inside your business.'),
  'license': spoken('Add a photo of your trading licence, if you have one.'),
  'password': spoken('Create a password of at least 8 characters.'),
  'confirm': spoken('Type the same password again.'),

  // Loan applications (client and startup)
  'apply': spoken('Choose a loan and enter the amount. Then tell us the reason for the loan and the growth or impact you expect.'),
  'loan_amount': spoken('How much do you want to borrow?'),
  'loan_reason': spoken('Tell us the reason for the loan.'),
  'expected_impact': spoken('Tell us the growth or impact you expect from the loan.'),
  'has_existing_loans': spoken(
    'Do you have any other loans right now? Include banks, SACCOs, VSLA groups, mobile money loans and money lenders.',
  ),
  'existing_loans_details': spoken('Tell us who you owe, how much is left and what you pay each month.'),

  // Staff applications
  'loan_kind': spoken('Choose a salary loan, or a business loan for your own business.'),
  'sales_two_weeks': spoken('How much money did you make two weeks ago?'),
  'loan_payout': spoken('How do you want to receive the money?'),
  'payout_phone': spoken('Enter the Mobile Money number to send the money to.'),
  'bank_name': spoken('Enter the name of your bank.'),
  'bank_account': spoken('Enter your account number.'),

  // What each other screen is for, said as it opens
  'login': spoken('Sign in with your email, phone number or username, and your password. If you have no account, tap Sign Up.'),
  'change_password': spoken('Enter your current password, then type the new password two times.'),
  'back_office_home': spoken('These are the loans and payments waiting for you. Tap a box to open it.'),
  'bo_reviews': spoken('These loan requests are waiting for your decision. Tap one to see it.'),
  'bo_review': spoken('Check the request. Then approve it, ask for more information, or reject it.'),
  'bo_topups': spoken('These top-up requests are waiting for your decision. Tap one to see it.'),
  'bo_topup': spoken('Check the request. Then approve it, ask for more information, or reject it.'),
  'bo_edits': spoken('These loans are not yet paid out. Tap one to change its amount or loan.'),
  'bo_edit': spoken('Change the amount, the loan or the reason, then save. A client gets a new offer to accept.'),
  'bo_payouts': spoken('These loans and top-ups are approved. Tap one when you have sent the money.'),
  'bo_disburse': spoken('Choose how the money was sent, then record the payout.'),
  'bo_slips': spoken('These payments are waiting for review. Tap one to see the slip.'),
  'bo_slip': spoken('Look at the slip. Approve the amount it shows, or reject it with a reason.'),
  'bo_checks': spoken('Nobody recorded sending the money for these loans. Tap one to answer.'),
  'bo_check': spoken('Say whether the money was sent. If it was, enter the date and how it was sent.'),
  'bo_dates': spoken('Find the loan or top-up, then tap it to correct the date it was paid out.'),
  'bo_date': spoken('Choose the correct date and give the reason, then save.'),
  'back_office': spoken('Your work is done on the Nsimbi website. This app is for officers, clients, startups and ESOs.'),
  'pay_amount': spoken('Enter the amount you paid.'),
  'pay_reference': spoken('Enter the transaction ID from the payment message or bank slip. This is optional.'),
  'pay_slip': spoken('Add a clear photo of your payment slip or payment message.'),
  'done': spoken('Thank you. It was sent. Read the message on the screen, then tap Done.'),
  'loan_history': spoken('These are your loans. Tap a loan to see its details.'),
  'loan_details': spoken('These are the details of your loan: the amount, what you have paid and what is left to pay.'),
  'my_loan': spoken('This shows how much you can borrow and where your loan has reached.'),
  'notifications': spoken('These are your messages about loans and payments. The newest is at the top.'),
  'offer': spoken('This is your loan offer. Check the amount, the fees and what you will pay back. Then accept it or decline it.'),
  'books': spoken('Keep your books here. Type or say what you sold and what you spent today.'),
  'books_check': spoken('Check that each amount is right before you save.'),
  'reports': spoken('This report shows your sales, your expenses and your profit.'),
  'credit': spoken('This is your credit score. Upload documents and pay on time to improve it.'),
  'credit_upload': spoken('Take a clear photo of the document, then send it.'),
  'help': spoken('Do you need help? Tap a phone number to call us, or copy our email address.'),
  'profile': spoken('These are your details. Tap Edit to change your contacts or your next of kin.'),
  'profile_edit': spoken('Change your contact details or your next of kin, then save.'),
  'startup_home': spoken("Here you can see your startup's loans, pay a loan or apply for financing."),
  'startup_contact': spoken("Check your startup's contact details. Change what is wrong, then save."),
  'eso_home': spoken('These are the startups you support. Tap Register a startup to add one.'),
  'eso_add': spoken("Fill in the startup's details and add its documents, then send."),
  'staff_home': spoken('Here you can log a trip, plan your week and see your clients and your trips.'),
  'my_clients': spoken('These are your clients. Those who are late to pay come first.'),
  'plan': spoken('This is your plan for the week: where you will go and who you will see.'),
  'plan_edit': spoken('Add each place you will visit and who you will see, then save the plan.'),
  'my_trips': spoken('These are the trips you logged and the money you spent this month.'),
  'trip_form': spoken('Fill in where you went, who you saw and what the trip cost, then save.'),
  'trip_saved': spoken('Your trip is saved.'),
  'trip_waiting': spoken('Your trip is kept on this phone. It will be sent when you are online.'),
};
