# Astro Bhushan — User App (Flutter)

User-side mobile application for [astrobhushan.com](https://astrobhushan.com/).
Companion to the admin app (`C:\wamp64\www\app-astro`).

## 📱 Screens

| Screen | Details |
|---|---|
| **Home** | Banner, services, astrologer profile, reviews (public) |
| **Appointment** | 2 tabs — Book 1-to-1 + History (Google Meet link) |
| **Chat** | 1-to-1 chat with Astro Bhushan, web-call (same engine as website) |
| **Settings** | Profile, Wallet (balance + recharge), policies, logout |

### Auth
- Login: Email + Password (Phone + OTP / Phone + Password — coming soon)
- Signup: Name, Email, Phone (required), Password → Email OTP verification
- Forgot Password: Email reset link

## 🔧 Setup

```bash
flutter create .           # regenerates ios/ etc. (android/ already exists)
flutter pub get
flutter run
```

> ⚠️ `android/app/google-services.json` is copied from the admin app with the
> package renamed. Register `com.astrobhushan.user` properly in the Firebase
> console and replace this file before release.

## 🔌 Server API expected at `https://astrobhushan.com/api/user/`

| Endpoint | Method | Purpose |
|---|---|---|
| `login.php` | POST | Email + password → JWT + user |
| `register.php` | POST | Create account, send OTP email |
| `verify_otp.php` | POST | Verify email OTP → JWT |
| `resend_otp.php` | POST | Resend OTP |
| `forgot_password.php` | POST | Send reset link |
| `register_device.php` | POST | Save FCM token |
| `unregister_device.php` | POST | Remove FCM token |
| `astrologer_info.php` | GET | Astrologer profile + rates + online status |
| `reviews.php` | GET | Testimonials |
| `book_appointment.php` | POST | Book 1-to-1 appointment |
| `appointments.php` | GET | Appointment history (with Google Meet URL) |
| `available_slots.php` | GET | Slots for a date |
| `messages.php` | GET | Chat messages (`after_id` for polling) |
| `send_message.php` | POST | Send chat message |
| `start_chat.php` | POST | Start chat session (checks wallet) |
| `request_call.php` | POST | Request web audio call |
| `chat_session.php` | GET | Session state |
| `wallet_balance.php` | GET | Wallet balance |
| `transactions.php` | GET | Transaction history |
| `create_recharge.php` | POST | Create recharge order → payment URL |

All authenticated endpoints take `Authorization: Bearer <JWT>`.

## 🚀 Build (Codemagic)

Same workflow as the admin app (`codemagic.yaml` to be added on first release).
