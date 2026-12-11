"""The legal documents, written once.

`python docs/legal/build.py` turns this into the in-app text
(mobile/lib/features/settings/legal_text.dart) and the public pages
(docs/site/*.html) the app stores link to.

Fill in COMPANY before publishing; anything in [brackets] shows as-is.
These texts describe how the app works as built. Have them reviewed by a
lawyer (Indian data protection law, the DPDP Act 2023, applies) before
launch.
"""

VERSION = '1.4'
UPDATED = '11 December 2026'

COMPANY = {
    'name': 'Artonym Private Limited',
    'address': 'Plot No. 1774, Floor II, Venkata Ramana Colony, Gokul Plots, Kukatpally, Hyderabad 500075, Telangana, India',
    'email': 'support@artonym.in',
    'grievance_officer': 'Akshay Varma',
    'grievance_email': 'support@artonym.in',
}

# Each document: title, short summary (bullets), then sections.
DOCS = {
    'privacy': {
        'title': 'Privacy Policy',
        'summary': [
            'We collect what you give us (your profile, work, messages and activity) and a little technical data, to run Art and Artist.',
            'Messages are encrypted when they travel and when they are stored, only the people in a chat can read it in the app, and they open on every phone you sign in to. We don’t read your chats; we see a message only if you include it in a report. Photos, videos and documents you send in a chat are kept in private storage that only the people in that chat can open.',
            'Your phone number is used to verify you and link invitations from productions. It is never shown on your profile.',
            'You choose who sees each professional detail, and you can download your data or delete your account at any time.',
            'Outside Art and Artist, anyone can see only a basic card for your profile (name, photo, craft, city and a short summary), and you can turn it off. Everything else needs signing in.',
            'We never sell your personal data and there is no advertising or tracking.',
        ],
        'sections': [
            ('Who we are',
             'Art and Artist is run by {name}, {address} ("we", "us"). We decide how and why your personal data is used, and we are responsible for it. This policy covers the Art and Artist apps for iPhone and Android and the website at www.artandartist.co.in. Questions about this policy: {email}.'),
            ('What we collect',
             'Account: your name, email address and how you sign in (email code, Google or Apple). If you verify a mobile number, that number.\n\n'
             'Profile: your craft, city, languages, bio, skills, professional details, photos, portfolio, showreel links, availability and the work you add. You decide who can see each professional detail (everyone, verified productions, or only you).\n\n'
             'Professional records: projects you start or are added to, and credits productions issue and you accept or correct.\n\n'
             'Activity: posts, likes, follows, saved items, interest in roles, reviews, event requests, reports you send, and who you block.\n\n'
             'Messages: messages are sent over encrypted connections and stored encrypted on our servers, and our access rules let only the people in a chat read it, on any phone they sign in to. Our team doesn’t read chats; we see messages only when you include them in a report. We do store who is in a chat and when messages are sent, so we can deliver them.\n\nFiles in chats: photos, videos and documents you send in a chat are stored privately on our servers. Only the people in that chat can open them, through links that expire after an hour. Photos and videos have their location and camera details removed before they are sent; documents are sent as they are, so check what a file contains before you share it.\n\n'
             'Productions: for a production house, its details and the document or listing it sends for verification.\n\n'
             'Technical: a notification address for your phone (if you allow notifications) and crash reports that don\'t include your name or contact details. On the website, your browser keeps your sign-in in its local storage; we use no cookies for advertising or tracking.'),
            ('Why we use it',
             'To run Art and Artist: show your profile and work, connect you with people and productions, deliver messages and notifications (including when someone follows you, or someone you follow posts; you can turn these off in Settings, Notifications), match you with roles, and keep credits accurate. This is necessary to provide the service you sign up for.\n\n'
             'To keep people safe: verify productions, review reports, stop spam and abuse (for example by limiting how fast an account can act), and enforce our guidelines.\n\n'
             'To fix problems: crash reports help us find and fix bugs.\n\n'
             'To email you about your account: a welcome when you join; messages you haven\'t read; credits, interest and invitations you haven\'t seen in the app; and a confirmation if you delete your account. Emails never include what\'s in your messages. You can turn off the message and activity emails in Settings, Notifications, or with the link in any of them.\n\n'
             'To tell you about Art and Artist (new features), only if you agreed to product emails at sign-up. You can change this in Settings, Notifications.'),
            ('Who can see what',
             'Outside Art and Artist, anyone (including search engines such as Google, and the previews apps like WhatsApp show for a shared link) can see a basic card for a profile: name, photo, craft or headline, city and the first lines of the bio. You can turn this off in Settings, Privacy and safety ("Show my profile outside Art and Artist"); a private profile never has one. Production houses, open roles and shared projects have a similar card (name or title, city, and for roles the project and who posted it).\n\n'
             'Everything else (work, credits, posts, contacts, messages and the rest of a profile) can be seen only by people signed in to Art and Artist. Your profile is visible to members unless you make it private. Professional details marked "Productions" are visible only to people acting for verified production houses, and those marked "Only you" to no one else.\n\n'
             'Your phone number and email are never shown on your profile. Private project information stays with the production and the people it involves until the production shares it. Messages are visible only to the people in the chat. A credit becomes public only after you accept it.'),
            ('Phone numbers and invitations',
             'A production can add you to a project by your mobile number before you join. When you verify that number, you see the invitation and choose "Yes, it\'s me" or "Not me". Once you claim it, the number is removed from the production\'s record.'),
            ('Who we share it with',
             'We don\'t sell your data or share it for advertising. We use these service providers, who process data only on our instructions:\n\n'
             'Clerk, for sign-in (account name, email, phone number).\n'
             'Supabase, for our database and file storage, hosted in Mumbai, India.\n'
             'Vercel, which hosts the website and its sign-in relay, keeps standard server logs (such as IP addresses) for a short time, and counts visits and measures page speed without cookies or anything that identifies you.\n'
             'Google Firebase, to deliver phone notifications (the notification says only who something is from, never message content).\n'
             'Resend, to send our emails (your name, your email address and what the email is about), stored in the United States.\n'
             'Sentry, for crash reports without your name or contact details, stored in the United States.\n\n'
             'Signing in with Google or Apple shares your name and email with us from that provider, under their terms. We may disclose data when the law requires it, or to protect people from serious harm.'),
            ('How long we keep it',
             'We keep your data while you have an account. If you delete your account, it is deactivated straight away (no one else can see it) and deleted for good after 30 days, unless you sign in again before then to restore it.\n\n'
             'When an account is deleted, its profile, posts, photos, settings, sign-in and the rest of its data are erased. Some records stay without your name: messages you sent remain in the other person\'s chat history (still encrypted), with any photos, videos or documents in them, and accepted credits stay on the film they belong to without a link to you. Backups are overwritten within 30 days.'),
            ('Security',
             'Data is encrypted when it travels and when it is stored, and access rules in our database decide who can read each record. No system is perfectly secure; if a breach affects you, we will tell you and the authorities as the law requires.'),
            ('Your rights',
             'You can see and correct most of your data in the app. You can ask for a copy of your data (Settings, Account, Download your data) and delete your account (Settings, Account, Delete account). You can withdraw consent to product emails in Settings. Under India\'s Digital Personal Data Protection Act, 2023, you can also ask us about how your data is used, ask for corrections and erasure, nominate someone to act for you, and raise a grievance.\n\n'
             'Grievance Officer: {grievance_officer}, {grievance_email}. We respond within the time the law sets. If you aren\'t satisfied, you can complain to the Data Protection Board of India.'),
            ('Age',
             'Art and Artist is for people aged 18 and over. We don\'t knowingly collect data from anyone younger; if we learn we have, we delete it.'),
            ('Changes to this policy',
             'If we change this policy in a way that matters, we tell you in the app and ask you to agree again before you continue. The version and date are at the top.'),
        ],
    },
    'terms': {
        'title': 'Terms of Service',
        'summary': [
            'Art and Artist is for people and organisations who make films to find each other, work together and keep a true record of their work.',
            'You must be 18 or older and use your real identity.',
            'Credits come from productions. You can accept or correct a credit, never create one for yourself.',
            'Anyone acting for a production house must be authorised by it and is responsible for what they publish for it.',
            'Nobody may charge people to apply for a role or audition.',
        ],
        'sections': [
            ('1. Who can use Art and Artist',
             'You must be at least 18, give accurate information about who you are, and have only one personal account. You can\'t use Art and Artist if we have removed you before, or if the law doesn\'t allow you to.'),
            ('2. Your account and identities',
             'You are responsible for your account and what happens on it. Keep your sign-in safe. You may act for a production house only if it has authorised you (see "Acting for an organisation").'),
            ('3. Credits and project records',
             'Productions issue credits for the work done on their projects. You can accept a credit, ask for a correction, or say it isn\'t you. An accepted credit is part of that film\'s record: it stays on the project even if you later delete your account, without a link to you.'),
            ('4. Roles, interest and messages',
             'Roles must describe real work honestly. Showing interest is free, and no one may ask for money to apply, audition or be considered. Be professional in messages. If you report a chat, you may choose to share recent messages with us so we can review it.'),
            ('5. Content you share',
             'You keep ownership of what you post. You give us a worldwide, non-exclusive, royalty-free licence to host, show and share it on Art and Artist as the service needs, for as long as it is on Art and Artist. Share only work you made or have the right to share. We may remove content that breaks these terms or our guidelines.\n\n'
             'Copyright complaints: if you believe something on Art and Artist uses your work without permission, write to {email} with the subject “Copyright complaint”. Include: the work and why you own it (or act for the owner); where it appears on Art and Artist (a link, or the profile and post); how to reach you; and a statement that what you say is true. We review complaints, usually within 48 hours, and remove content that infringes. We tell the person who posted it, and they can reply with their side to the same address. We remove the accounts of people who repeatedly post others’ work.'),
            ('6. Safety, reporting and enforcement',
             'Follow our Community and professional conduct guidelines. You can report people, productions, projects, roles, posts, reviews and chats, and block anyone. We review reports, most within 24 hours, and may warn, remove content, restrict features, or suspend or remove accounts. If you think we got it wrong, write to {email} to ask for a review.'),
            ('7. Ending your account',
             'You can delete your account at any time in Settings. It is deactivated straight away and deleted after 30 days unless you sign in again. We may suspend or end accounts that break these terms, putting safety first.'),
            ('8. Our service',
             'We work to keep Art and Artist available and accurate, but we provide it "as is". We aren\'t a party to agreements between members, and we don\'t guarantee work, payment or the conduct of others. To the extent the law allows, we aren\'t liable for indirect losses. Nothing in these terms limits rights you have under consumer law.'),
            ('9. Law and disputes',
             'These terms are governed by the laws of India. Courts at Hyderabad, Telangana have jurisdiction, subject to any rights you have to bring a claim where you live.'),
            ('10. Changes to these terms',
             'If we change these terms in a way that matters, we tell you in the app and ask you to agree again before you continue. Contact: {name}, {address}, {email}.'),
        ],
    },
    'guidelines': {
        'title': 'Community and professional conduct',
        'summary': [
            'Be who you are. No fake profiles and no pretending to be a person or a production.',
            'No asking for money to apply, audition or be considered.',
            'No harassment, threats or unwanted advances, in public or in messages.',
            'Describe roles and projects honestly.',
            'Share only work you made or have the right to share.',
        ],
        'sections': [
            ('Why these rules exist',
             'Art and Artist works only if people can trust who they\'re dealing with. These rules protect people looking for work, the productions hiring them, and the record of who made what.'),
            ('Not allowed',
             'Impersonating anyone; fake or duplicate accounts; fake roles or productions; charging or asking for fees to apply, audition or be considered; harassment, hate, threats, sexual content or unwanted advances; sharing someone\'s private information; spam; content you don\'t have the rights to; anything illegal.'),
            ('What happens if rules are broken',
             'Depending on how serious it is: a warning, removal of the content, limits on features, suspension, or removal of the account. Serious safety risks are acted on straight away and may be reported to the authorities. To ask for a review of a decision, write to {email}.'),
        ],
    },
}

# What only the in-app summaries need (no page of their own).
IN_APP_ONLY = {
    'blocking': ('How blocking works', [
        'Blocking hides you from each other: profiles, work, roles, search, interest and messages.',
        'They aren’t told.',
        'Shared credits stay on both profiles. Credits are a record, not a connection.',
        'Unblock any time from their page or Settings.',
    ]),
    'reporting': ('How reporting works', [
        'You can report a person, a production, a project, a role, a post, a review or a chat from its menu.',
        'Art and Artist’s team reviews reports, most within 24 hours, and urgent safety reports first.',
        'We don’t read chats, so we see only the messages you choose to include in a report.',
        'The person you report is never told who reported them.',
    ]),
    'authority': ('Acting for an organisation', [
        'You confirm you’re authorised by the organisation to act for it on Art and Artist.',
        'What you publish for it (projects, roles, messages, credits) is on its behalf.',
        'The organisation can remove your access at any time. Your own profile and credits stay yours.',
    ], [
        ('Responsibility',
         'By acting for an organisation you confirm you have its authority. The organisation is responsible for what is published on its behalf, and you are responsible for acting within the authority it gave you. If you lose that authority, stop acting for it; any member can be removed by the organisation.'),
    ]),
}

SUPPORT_PAGE = {
    'title': 'Help and support',
    'body': [
        'Email {email} about anything: a problem signing in, a credit, a role, a report, your data or your account. We reply within two working days; reports of abuse are reviewed within 24 hours.',
        'Report or block someone in the app: open their profile, post, role or chat, tap the three dots (⋯), then Report or Block. Blocked people can no longer see you or message you.',
        'Sign-in: use the same way you signed up (email code, Google or Apple). An email code arrives within a minute; check spam if it doesn’t.',
        'Your data: Profile, Settings, Account has "Agreements and download" (a copy of your data) and "Delete account". Without the app, see https://www.artandartist.co.in/delete-account.',
        'Art and Artist is run by {name}, {address}.',
    ],
}

DELETE_PAGE = {
    'title': 'Delete your Art and Artist account',
    'body': [
        'In the app: open Profile, then Settings (the gear), Account, Delete account, and confirm. Your account is deactivated straight away and deleted for good after 30 days. Signing in again within 30 days restores it.',
        'Without the app: email {email} from the address you signed up with, with the subject "Delete my account". We confirm by email and delete the account within 30 days.',
        'What is deleted: your profile, photos, posts, follows, saved items, interest, reviews, settings, phone number, sign-in and the rest of your account data.',
        'What stays, without your name: messages you sent remain in the other person’s chat history (encrypted), with any photos, videos or documents in them, and credits you accepted stay on the film they belong to, without a link to you. Backups are overwritten within 30 days.',
    ],
}
