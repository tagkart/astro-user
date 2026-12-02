class StaticPage {
  final String slug;
  final String title;
  final String content; // fallback content if API empty

  const StaticPage({required this.slug, required this.title, required this.content});

  static const StaticPage privacy = StaticPage(
    slug: 'privacy',
    title: 'Privacy Policy',
    content: '''
At Astro Bhushan, accessible from astrobhushan.com, one of our main priorities is the privacy of our visitors. This Privacy Policy document contains types of information that is collected and recorded by Astro Bhushan and how we use it.

**Information We Collect**

- Personal information you provide during registration (name, email, phone number)
- Consultation history and chat messages with the astrologer
- Wallet transaction records
- Device information for delivering notifications

**How We Use Your Information**

- To provide and maintain our consultation services
- To notify you about changes to our services
- To provide customer support
- To gather analysis so we can improve our services
- To monitor the usage of our services

**Data Security**

Your data is stored securely with encrypted connections. Payment information is processed by secure payment gateways and is never stored on our servers.

**Third-Party Services**

We use third-party services (payment gateways, Google Meet for appointments, notification services) that may collect information as per their own privacy policies.

**Your Rights**

You may request deletion of your account and associated data at any time by contacting support.

**Contact**

For any privacy-related queries, please reach out via the Contact section on our website.
''',
  );

  static const StaticPage terms = StaticPage(
    slug: 'terms',
    title: 'Terms & Conditions',
    content: '''
By accessing astrobhushan.com or using the Astro Bhushan mobile application, you agree to be bound by these terms and conditions.

**1. Service Description**

Astro Bhushan provides astrology consultation services (Vedic Astrology, Tarot Reading, Vastu Consultation, Numerology) via chat, audio call, and scheduled appointments through Google Meet.

**2. Account Registration**

- You must provide accurate information during registration
- One account per person; multiple accounts may be suspended
- You are responsible for maintaining the confidentiality of your password

**3. Wallet & Recharge**

- Wallet balance can be used only for consultation services on this platform
- Recharge amounts are non-refundable once used for consultations
- Per-minute charges apply as displayed before starting any chat or call

**4. Consultation Charges**

- Chat and call consultations are charged per minute from your wallet balance
- Consultation starts only when sufficient balance is available
- 1-to-1 appointments are charged as per the booked slot

**5. Advice Disclaimer**

Astrology guidance is advisory in nature. Astro Bhushan is not responsible for decisions taken based on consultations. Our services are not a substitute for professional medical, legal, or financial advice.

**6. Acceptable Use**

You agree not to misuse the chat/call services, harass the astrologer, or share inappropriate content. Accounts violating this may be terminated without refund.

**7. Appointments**

Appointment timings are in Indian Standard Time (IST). Please join Google Meet 5 minutes before your scheduled time.
''',
  );

  static const StaticPage refund = StaticPage(
    slug: 'refund',
    title: 'Refund Policy',
    content: '''
**Wallet Recharge**

- Unused wallet balance recharge made within the last 7 days may be refunded on request, subject to a review
- Recharges made using promotional offers or coupons are non-refundable

**Consultation Charges**

- Per-minute chat and call charges are deducted for time actually used
- If you face a technical issue (call drop, poor audio from our side), the deducted amount for the affected period will be credited back to your wallet after verification
- Refund requests for technical issues must be raised within 24 hours of the consultation

**Appointments**

- Appointments can be cancelled up to 4 hours before the scheduled time for a full wallet credit
- Cancellations within 4 hours of the appointment are non-refundable
- If the astrologer is unavailable at the scheduled time, you will receive a full wallet credit or a free reschedule

**How to Request**

Contact support from the website's Contact section with your registered email, transaction ID, and issue details. Refunds are processed within 5-7 working days to the original payment method or as wallet credit.
''',
  );

  static const StaticPage about = StaticPage(
    slug: 'about',
    title: 'About Astro Bhushan',
    content: '''
Astro Bhushan Suryakant Lawange — India's trusted astrologer with over 20,000 consultations and a 4.9/5 client rating.

**Our Services**

- Vedic Astrology: Accurate birth-chart analysis, dashas, and remedies for career, marriage, and health
- Tarot Reading: Intuitive tarot guidance for clarity on your present questions and future path
- Vastu Consultation: Harmonize your home and workspace energies for prosperity and peace
- Numerology: Discover the influence of numbers on your personality, life path, relationships, and opportunities

**How It Works**

1. Create your free account
2. Recharge your wallet securely
3. Start consultation — pay only per minute used

Book a 1-to-1 video appointment via Google Meet or connect instantly through chat and audio call.

**Why Choose Us**

- Authentic Vedic wisdom
- Honest guidance, no false promises
- Flexible per-minute pricing
- 100% private consultations
''',
  );
}
