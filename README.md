# Transaction Alert

Transaction Alert checks SePay for incoming bank transfers while the iPhone app is open. It can speak each new amount and display a local iOS notification in Vietnamese or English. It works with the merchant’s existing QR code.

## Run in Xcode

1. Extract the project and open `Transaction Alert.xcodeproj` in Xcode 16 or later. The app targets iOS 17 and later.
2. To try the app on a simulator, select an iPhone simulator and run the **Transaction Alert** scheme.
3. To run on an iPhone with a free Apple Account, add your account under **Xcode → Settings → Accounts**. Under **Signing & Capabilities** for the app target, select your **Personal Team** and leave **Automatically manage signing** enabled. If Xcode asks for a unique bundle identifier, change `vn.transactionalert.app` to one you control. Select your connected iPhone and run. Follow Xcode’s prompts if the iPhone needs Developer Mode or device trust.
4. Choose **Try with sample payments**. In **Settings → Payment notifications**, tap **Allow notifications** and **Send test notification**. In **Today**, tap **Simulate a payment** to try both alerts. To hear the standard iOS alert sound for a simulated payment, turn off **Spoken payments** first.

## Connect SePay

1. Link the receiving bank account in SePay and create an API token under **Company settings → API Keys**. In the app, choose **Connect SePay**, paste the token, and select the account that receives payments from your QR code. Choose **Test** for a SePay Test Mode token.
2. In onboarding, play the sample amount and allow payment notifications. You can also change these settings later. Keep Transaction Alert open while accepting payments.
3. Try a new payment on the selected account and verify that it appears in **Activity**. The local notification shows the amount. Speech is enabled by default. When speech is off or unavailable, the notification requests the standard iOS sound, subject to the phone’s notification and sound settings.

The iPhone checks SePay roughly every five seconds while the app is open. The first sync imports existing receipts silently. Older payments discovered when the app reopens are added to Activity without a new alert. Keep the phone awake and the app visible for timely payment alerts. Checking for new transfers resumes when the app becomes active.

The SePay token is stored in Keychain and the transfer history is stored on the iPhone. The app requests standard iOS local notification permission. Apple remote push signing and server pairing are unnecessary for this project.

## Integration references

- [SePay v2 transaction list](https://developer.sepay.vn/vi/sepay-api/v2/giao-dich/danh-sach)
- [SePay v2 bank account list](https://developer.sepay.vn/vi/sepay-api/v2/tai-khoan-ngan-hang/danh-sach)
- [Apple local notifications](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app)
