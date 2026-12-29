-- compat: expand
-- Lab: accept the optional account-wide repeat interval. Existing rows are unchanged.
ALTER TABLE "account_settings" DROP CONSTRAINT "account_settings_key_check";--> statement-breakpoint
ALTER TABLE "account_settings" ADD CONSTRAINT "account_settings_key_check" CHECK ("account_settings"."key" ~ '^(reminders\.(snoozeMinutes|repeatMinutes)|reminders\.(routine|person)\.[0-9a-f-]{36}|recordedBy|asNeeded\.inStats|medications\.siblingDetection|today\.noticesLater|appearance\.(text|colors)|language)$');
