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
};
