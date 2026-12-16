# BISA communications setup

The Communications tab is part of the existing BISA admin dashboard. Member preferences are saved in Supabase, and the send operation runs only in the Supabase Edge Function. Provider credentials must never be committed to GitHub or placed in browser JavaScript.

## Recipient safeguards

- A member must sign in and explicitly opt in to each channel: email, SMS, and/or WhatsApp.
- Email campaigns go only to Supabase Auth users with a confirmed email address.
- SMS and WhatsApp require a phone number in international E.164 format (for Ghana, for example, +233…).
- Admins choose either confirmed opted-in members or owners with at least one approved business.
- The dashboard previews the eligible recipient count before the admin confirms sending.
- Campaigns and masked delivery destinations are recorded in Supabase.
- Use relevant, respectful messages. Do not upload or import contact lists or message people who have not opted in.

## Providers selected

### Email — Resend
Resend offers a free tier currently listed as 3,000 emails/month and 100 emails/day. Verify a sending domain in Resend and use an address on that verified domain for the sender. The free tier and quotas can change; check the current plan before launch.

Supabase Edge Function secrets:
- RESEND_API_KEY
- BISA_EMAIL_FROM — for example: BISA Updates <updates@your-verified-domain>

### Ghana SMS — Arkesel
Arkesel is the selected SMS gateway because it is built for Ghana and documents an SMS sandbox, initial test credits, local sender IDs and pay-as-you-go credit plans. The sender ID must be approved before production sending. Test in sandbox first and check current credit pricing.

Supabase Edge Function secrets:
- ARKESEL_API_KEY
- ARKESEL_SENDER_ID — the approved sender ID for BISA

### WhatsApp — Meta WhatsApp Business Cloud API
WhatsApp business-initiated messages must use an approved Meta message template outside the 24-hour customer-service window. BISA's sender expects a template with one body variable ({{1}}) into which the personalised message is placed. Create and get that template approved in WhatsApp Manager before enabling this channel. Meta message charges may apply.

Supabase Edge Function secrets:
- WHATSAPP_ACCESS_TOKEN
- WHATSAPP_PHONE_NUMBER_ID
- WHATSAPP_TEMPLATE_NAME — exact approved template name
- WHATSAPP_TEMPLATE_LANGUAGE — optional; defaults to en

## Add secrets safely

In the Supabase Dashboard for project `vrgbataasdiyyhtsmjsp`, open **Edge Functions → Secrets** and add the provider values above. Do not send API keys in ChatGPT, email, or GitHub. The function also uses Supabase's built-in server credentials; do not copy a service-role or secret key into the website.

## Launch checklist

1. Add the Resend API key and verify the BISA sending domain.
2. Create an Arkesel account, test in sandbox, request approval for the BISA sender ID, then add the live API key and approved sender ID.
3. Set up the Meta WhatsApp Business account, create the approved template, and add the template credentials.
4. Sign in to BISA, save channel preferences, and add a valid phone number before enabling SMS/WhatsApp.
5. Send a small test campaign to opted-in accounts first and review the campaign history and provider delivery reports.

Provider reference pages:
- Resend pricing: https://resend.com/pricing
- Arkesel Ghana SMS API: https://arkesel.com/developer-api/ghana/
- Arkesel developer API: https://developers.arkesel.com/
- Meta WhatsApp Business Platform: https://developers.facebook.com/docs/whatsapp/cloud-api/
