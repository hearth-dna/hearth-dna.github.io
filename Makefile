.PHONY: help dev dev-stop dev-status test lint \
	frontend-install frontend-run frontend-build frontend-build-archive frontend-build-pages \
	frontend-preview-pages pages-site frontend-test frontend-fixtures frontend-lint pages-deploy \
	kb-build \
	mobile-assets mobile-i18n mobile-kb mobile-body android android-build android-install android-test android-lint android-logs android-clean \
	android-keystore android-bundle android-verify android-publish android-listing _android-release-ready \
	ios ios-generate ios-build ios-test ios-clean ios-archive ios-ipa ios-verify ios-testflight \
	ios-testflight-status ios-submit _ios-release-ready \
	mobile-secrets

.DEFAULT_GOAL := help

help: ## Show this help message
	@echo "Hearth - Development Commands"
	@echo ""
	@grep -E '^[a-zA-Z0-9_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'

# Shared
# ======
# Values resolve in order: an already-exported shell var, then root .env.local, then root .env.
# Both files are gitignored. .env.local is where the publishing secrets go.
dotenv = $(shell grep -hs '^$(1)=' .env.local .env | head -n 1 | cut -d= -f2-)

test: frontend-test ## Run every test suite (Vitest)

lint: frontend-lint ## Biome check

# Frontend
# ========
FRONTEND_DIR := frontend

frontend-install: ## Install frontend npm dependencies
	cd $(FRONTEND_DIR) && npm install

frontend-run: ## Run the PWA locally (Vite dev server, foreground)
	cd $(FRONTEND_DIR) && npm run dev

frontend-build: ## Type-check and build the production bundle (frontend/dist/, archive template included)
	cd $(FRONTEND_DIR) && npm run build

frontend-build-archive: ## Build only the single-file portable archive template (frontend/dist-archive/)
	cd $(FRONTEND_DIR) && npm run build:archive

frontend-build-pages: ## Build the GitHub Pages bundle (adds the 404.html SPA fallback)
	cd $(FRONTEND_DIR) && npm run build:pages

# The repository link on the landing page and in Settings; the Pages workflow passes the real one.
REPO_URL ?= \#
# The address on the privacy page; the Pages workflow passes the real one, the placeholder stays in git.
CONTACT_EMAIL ?= contact@hearth.example
# The site's own address, for the canonical links, the sitemap and link previews; the Pages workflow
# passes the real one, the placeholder stays in git.
SITE_URL ?= https://hearth.example
# The Search Console ownership token (its "HTML tag" method); unset, the tag is left out.
GOOGLE_SITE_VERIFICATION ?=

pages-site: frontend-build-pages ## Assemble the GitHub Pages site in .site/: landing at /, the app at /app/
	rm -rf .site && mkdir -p .site
	cp -R landing/. .site/
	cp -R $(FRONTEND_DIR)/dist .site/app
	mv .site/app/404.html .site/404.html
	perl -pi -e 's|\{\{REPO_URL\}\}|$(REPO_URL)|g' .site/*.html
	perl -pi -e 's|\{\{SITE_URL\}\}|$(SITE_URL)|g' .site/*.html .site/robots.txt .site/sitemap.xml
	GOOGLE_SITE_VERIFICATION='$(GOOGLE_SITE_VERIFICATION)' perl -ni -e \
		'next if /google-site-verification/ && !$$ENV{GOOGLE_SITE_VERIFICATION}; s|\{\{GOOGLE_SITE_VERIFICATION\}\}|$$ENV{GOOGLE_SITE_VERIFICATION}|; print' .site/index.html
	CONTACT_EMAIL='$(CONTACT_EMAIL)' perl -pi -e 's|\{\{CONTACT_EMAIL\}\}|$$ENV{CONTACT_EMAIL}|g' .site/*.html

frontend-preview-pages: pages-site ## Serve the assembled Pages site locally on :5181, as Pages does
	node $(FRONTEND_DIR)/scripts/serve-site.mjs .site 5181

frontend-test: ## Run frontend unit tests (Vitest)
	cd $(FRONTEND_DIR) && npm run test

frontend-fixtures: ## Rewrite the synthetic backup fixtures (frontend/src/export/fixtures/)
	cd $(FRONTEND_DIR) && WRITE_FIXTURES=1 npx vitest run src/export/fixtures/build.test.ts

frontend-lint: ## Biome check
	cd $(FRONTEND_DIR) && npm run lint

# Publishing runs in Actions: actions/deploy-pages needs the workflow's OIDC token, so there is no
# local equivalent. This only presses the button.
pages-deploy: ## Trigger the GitHub Pages deploy workflow
	gh workflow run pages.yml

# Knowledge base
# ==============
kb-build: ## Build frontend/public/kb.json from kb/reviewed/*.json
	python3 kb/build_kb.py

# Mobile apps
# ===========
# Native apps: Compose on Android, SwiftUI on iOS, each with its own data layer
# (docs/decisions/0010-native-apps.md). They share the web's string catalogue and knowledge base,
# copied in by `mobile-assets`, a prerequisite of every build target below.
MOBILE_DIR := mobile
ANDROID_DIR := $(MOBILE_DIR)/android
IOS_DIR := $(MOBILE_DIR)/ios
ANDROID_I18N := $(ANDROID_DIR)/app/src/main/assets/i18n
IOS_I18N := $(IOS_DIR)/Hearth/I18n
ANDROID_KB := $(ANDROID_DIR)/app/src/main/assets/kb.json
IOS_KB := $(IOS_DIR)/Hearth/Resources/kb.json
ANDROID_BODY := $(ANDROID_DIR)/app/src/main/assets/body-figures.json
IOS_BODY := $(IOS_DIR)/Hearth/Resources/body-figures.json
# Android Studio's bundled JDK, the same default as ../sentio. Override on a machine that keeps
# its JDK elsewhere: `make android ANDROID_JAVA_HOME=/path/to/jdk`.
ANDROID_JAVA_HOME ?= $(HOME)/tools/mobile/android-studio/jbr
# The SDK, passed as an environment variable rather than through a local.properties file: that file
# is machine-specific and would either be committed (wrong) or missing on a clean checkout (broken).
ANDROID_SDK_HOME ?= $(HOME)/Android/Sdk
GRADLE = JAVA_HOME=$(ANDROID_JAVA_HOME) ANDROID_HOME=$(ANDROID_SDK_HOME) ./gradlew

# Publishing inputs. Every one of them resolves from an exported shell variable first, then the
# gitignored root .env.local or .env — never from a committed file (docs/runbook/store-release.md). The apps
# build and run without any of them; only the store targets require them, and they say which one
# is missing rather than failing inside Gradle or fastlane.
HEARTH_APPLICATION_ID ?= $(call dotenv,HEARTH_APPLICATION_ID)
# The committed placeholder, used for every debug build. `.example` is the reserved TLD.
ANDROID_APP_ID := $(or $(HEARTH_APPLICATION_ID),example.hearth.app)
ANDROID_KEYSTORE_PATH ?= $(or $(call dotenv,ANDROID_KEYSTORE_PATH),$(HOME)/.hearth/hearth-upload.jks)
ANDROID_KEYSTORE_PASSWORD ?= $(call dotenv,ANDROID_KEYSTORE_PASSWORD)
ANDROID_KEY_ALIAS ?= $(or $(call dotenv,ANDROID_KEY_ALIAS),upload)
ANDROID_KEY_PASSWORD ?= $(or $(call dotenv,ANDROID_KEY_PASSWORD),$(ANDROID_KEYSTORE_PASSWORD))
PLAY_SERVICE_ACCOUNT_JSON ?= $(call dotenv,PLAY_SERVICE_ACCOUNT_JSON)
APPLE_TEAM_ID ?= $(call dotenv,APPLE_TEAM_ID)
ASC_KEY_ID ?= $(call dotenv,ASC_KEY_ID)
ASC_ISSUER_ID ?= $(call dotenv,ASC_ISSUER_ID)
ASC_KEY_PATH ?= $(call dotenv,ASC_KEY_PATH)
# Name of an installed App Store provisioning profile. Set, the export signs manually with it and
# the Apple Distribution certificate in the keychain (CI); unset, Xcode signs automatically.
IOS_EXPORT_PROFILE ?= $(call dotenv,IOS_EXPORT_PROFILE)
# Cloud backup buttons (docs/runbook/cloud-backups.md). Unset means the button is not offered.
HEARTH_GOOGLE_DRIVE ?= $(call dotenv,HEARTH_GOOGLE_DRIVE)
HEARTH_DROPBOX_APP_KEY ?= $(call dotenv,HEARTH_DROPBOX_APP_KEY)
# Where the source code is published, shown in Settings (AGPL-3.0). Required to publish.
HEARTH_SOURCE_URL ?= $(call dotenv,HEARTH_SOURCE_URL)
HEARTH_GOOGLE_IOS_CLIENT_ID ?= $(call dotenv,HEARTH_GOOGLE_IOS_CLIENT_ID)
CLOUD_ENV = HEARTH_GOOGLE_DRIVE=$(HEARTH_GOOGLE_DRIVE) HEARTH_DROPBOX_APP_KEY=$(HEARTH_DROPBOX_APP_KEY) HEARTH_SOURCE_URL=$(HEARTH_SOURCE_URL)
# The same two for xcodebuild, as build settings that Info.plist reads.
IOS_CLOUD_SETTINGS = HEARTH_GOOGLE_IOS_CLIENT_ID=$(HEARTH_GOOGLE_IOS_CLIENT_ID) HEARTH_DROPBOX_APP_KEY=$(HEARTH_DROPBOX_APP_KEY) \
	HEARTH_SOURCE_URL=$(HEARTH_SOURCE_URL)

# Passed through the environment rather than as -P flags: a `-PRELEASE_KEYSTORE_PASSWORD=...` is
# visible to every process on the machine in `ps`, while /proc/<pid>/environ is readable only by
# its owner.
ANDROID_RELEASE_ENV = HEARTH_APPLICATION_ID=$(ANDROID_APP_ID) $(CLOUD_ENV) \
	HEARTH_RELEASE_KEYSTORE_PATH=$(ANDROID_KEYSTORE_PATH) \
	HEARTH_RELEASE_KEYSTORE_PASSWORD=$(ANDROID_KEYSTORE_PASSWORD) \
	HEARTH_RELEASE_KEY_ALIAS=$(ANDROID_KEY_ALIAS) \
	HEARTH_RELEASE_KEY_PASSWORD=$(ANDROID_KEY_PASSWORD)

# adb refuses to guess when more than one transport is attached, and an emulator that died leaves an
# `offline` one behind that still counts. Pick the single device that is actually online, or the one
# named by ANDROID_SERIAL, and export it so every adb call in the recipe goes to the same device.
define adb_device
	set -- $${ANDROID_SERIAL:-$$(adb devices | awk 'NR > 1 && $$2 == "device" { print $$1 }')}; \
	if [ $$# -eq 0 ]; then echo "Error: no device — connect one and enable USB debugging"; exit 1; fi; \
	if [ $$# -gt 1 ]; then echo "Error: $$# devices online ($$*) — choose one with ANDROID_SERIAL=<serial>"; exit 1; fi; \
	export ANDROID_SERIAL=$$1
endef

define require_var
	@if [ -z "$(2)" ]; then \
		echo "Error: $(1) is not set — see docs/runbook/store-release.md"; exit 1; \
	fi
endef

mobile-i18n: ## Copy the web's strings into both native apps (ADR 0010)
	@node $(FRONTEND_DIR)/scripts/mobile-i18n.mjs $(ANDROID_I18N) $(IOS_I18N)

mobile-kb: ## Copy the knowledge base (frontend/public/kb.json) into both native apps
	@mkdir -p $(dir $(ANDROID_KB)) $(dir $(IOS_KB))
	@cp $(FRONTEND_DIR)/public/kb.json $(ANDROID_KB)
	@cp $(FRONTEND_DIR)/public/kb.json $(IOS_KB)

mobile-body: ## Copy the body map's figures (mobile/body-figures.json, built from the web's) into both apps
	@mkdir -p $(dir $(ANDROID_BODY)) $(dir $(IOS_BODY))
	@cp $(MOBILE_DIR)/body-figures.json $(ANDROID_BODY)
	@cp $(MOBILE_DIR)/body-figures.json $(IOS_BODY)

mobile-assets: mobile-i18n mobile-kb mobile-body ## Copy the strings, the knowledge base and the body figures into both apps

android: android-install ## Alias for android-install

android-build: mobile-assets ## Build the debug APK without installing
	cd $(ANDROID_DIR) && HEARTH_APPLICATION_ID=$(ANDROID_APP_ID) $(CLOUD_ENV) $(GRADLE) :app:assembleDebug
	@echo "APK: $(ANDROID_DIR)/app/build/outputs/apk/debug/app-debug.apk"

android-install: android-build ## Build and install the debug app on a connected device (ANDROID_SERIAL= picks one of several)
	@$(adb_device); \
	echo "Installing on $$ANDROID_SERIAL"; \
	adb install -r $(ANDROID_DIR)/app/build/outputs/apk/debug/app-debug.apk && \
	{ adb shell monkey -p $(ANDROID_APP_ID).debug -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || \
	  { echo "Error: installed, but could not launch $(ANDROID_APP_ID).debug"; exit 1; }; }

android-test: ## Run the unit tests (JVM, no device needed)
	cd $(ANDROID_DIR) && $(GRADLE) :app:testDebugUnitTest

android-lint: ## Run Android Lint on the shell
	cd $(ANDROID_DIR) && $(GRADLE) :app:lintDebug

android-logs: ## Follow the app's logs (requires a connected device)
	@$(adb_device); \
	adb logcat --pid=$$(adb shell pidof -s $(ANDROID_APP_ID).debug)

android-clean: ## Clean Android build artifacts and the copied assets
	cd $(ANDROID_DIR) && $(GRADLE) clean
	rm -rf $(ANDROID_I18N) $(ANDROID_KB) $(ANDROID_BODY)

# The iOS targets need macOS and Xcode; on Linux they say so instead of failing obscurely.
define require_macos
	@if [ "$$(uname -s)" != "Darwin" ]; then echo "Error: $(1) needs macOS with Xcode"; exit 1; fi
endef

ios: ios-build ## Alias for ios-build

# The simulator the build and the tests run on. CI picks one its Xcode has.
IOS_SIMULATOR ?= iPhone 16
# -quiet hides the assertion text of a failing test; CI clears it.
IOS_TEST_FLAGS ?= -quiet

ios-generate: ## Regenerate mobile/ios/Hearth.xcodeproj from project.yml (macOS)
	$(call require_macos,ios-generate)
	@command -v xcodegen >/dev/null 2>&1 || { echo "Error: xcodegen not found (brew install xcodegen)"; exit 1; }
	cd $(IOS_DIR) && xcodegen generate

ios-build: mobile-assets ios-generate ## Build and run the app on a simulator (macOS)
	$(call require_macos,ios-build)
	xcodebuild build -project $(IOS_DIR)/Hearth.xcodeproj -scheme Hearth \
		-destination "platform=iOS Simulator,name=$(IOS_SIMULATOR)" -quiet \
		$(IOS_CLOUD_SETTINGS)

ios-test: mobile-assets ios-generate ## Run the iOS unit tests on a simulator (macOS)
	$(call require_macos,ios-test)
	xcodebuild test -project $(IOS_DIR)/Hearth.xcodeproj -scheme Hearth \
		-destination "platform=iOS Simulator,name=$(IOS_SIMULATOR)" $(IOS_TEST_FLAGS) \
		$(IOS_CLOUD_SETTINGS)

ios-clean: ## Clean iOS build artifacts and the copied assets
	rm -rf $(IOS_DIR)/Hearth.xcodeproj $(IOS_DIR)/build $(IOS_I18N) $(IOS_KB) $(IOS_BODY)

# Store releases
# --------------
# The flow is: keystore once, then bundle -> verify -> publish per release. Everything these need
# is listed by `make mobile-secrets`, and the runbook is docs/runbook/store-release.md.
ANDROID_AAB := $(ANDROID_DIR)/app/build/outputs/bundle/release/app-release.aab
ANDROID_MAPPING := $(ANDROID_DIR)/app/build/outputs/mapping/release/mapping.txt
# From the JDK, not the PATH: a machine with the Android toolchain need not have a system JDK, and
# `keytool: not found` is a poor way to learn that.
KEYTOOL := $(ANDROID_JAVA_HOME)/bin/keytool
# `:env` rather than a literal argument, for both tools: a password on a command line is visible to
# every process on the machine through `ps`.

android-keystore: ## Create the Play upload keystore (once, outside the repo)
	$(call require_var,ANDROID_KEYSTORE_PASSWORD,$(ANDROID_KEYSTORE_PASSWORD))
	@if [ -f "$(ANDROID_KEYSTORE_PATH)" ]; then \
		echo "Error: $(ANDROID_KEYSTORE_PATH) already exists — refusing to overwrite it."; \
		echo "Losing this file means never being able to update the published app again."; exit 1; \
	fi
	@mkdir -p "$$(dirname $(ANDROID_KEYSTORE_PATH))"
	@test -x "$(KEYTOOL)" || { echo "Error: no keytool at $(KEYTOOL) — set ANDROID_JAVA_HOME"; exit 1; }
	@KS_PASS="$(ANDROID_KEYSTORE_PASSWORD)" KEY_PASS="$(ANDROID_KEY_PASSWORD)" \
		"$(KEYTOOL)" -genkeypair -v -keystore "$(ANDROID_KEYSTORE_PATH)" -alias "$(ANDROID_KEY_ALIAS)" \
		-keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Hearth upload key" \
		-storepass:env KS_PASS -keypass:env KEY_PASS
	@chmod 600 "$(ANDROID_KEYSTORE_PATH)"
	@echo ""
	@echo "Created $(ANDROID_KEYSTORE_PATH)."
	@echo "Back it up somewhere you will still have in ten years: without it the published app"
	@echo "can never be updated, only replaced by a new listing."

# The credentials are checked before `mobile-assets` rather than after it, so a missing variable
# costs a message instead of a build.
_android-release-ready:
	$(call require_var,HEARTH_APPLICATION_ID,$(HEARTH_APPLICATION_ID))
	$(call require_var,HEARTH_SOURCE_URL,$(HEARTH_SOURCE_URL))
	$(call require_var,ANDROID_KEYSTORE_PASSWORD,$(ANDROID_KEYSTORE_PASSWORD))
	@test -f "$(ANDROID_KEYSTORE_PATH)" || { echo "Error: no keystore at $(ANDROID_KEYSTORE_PATH) — run 'make android-keystore'"; exit 1; }

android-bundle: _android-release-ready mobile-assets ## Build the signed release AAB for Play
	cd $(ANDROID_DIR) && $(ANDROID_RELEASE_ENV) $(GRADLE) :app:bundleRelease
	@$(MAKE) android-verify

android-verify: ## Check the built AAB before it goes anywhere near Play
	@test -f "$(ANDROID_AAB)" || { echo "Error: no AAB at $(ANDROID_AAB) — run 'make android-bundle'"; exit 1; }
	@case "$(ANDROID_APP_ID)" in example.*) \
		echo "Error: the placeholder id $(ANDROID_APP_ID) is still in use. Set HEARTH_APPLICATION_ID."; exit 1;; esac
	@# Read the id out of the artifact rather than trusting the variable: a stale AAB from an
	@# earlier build would otherwise pass this check and be uploaded to the wrong listing.
	@# The manifest inside an AAB is protobuf, so the id is read as a string: it appears as the
	@# start of its own entry, followed by a length byte rather than by more of the name.
	@id_re=$$(printf '%s' "$(ANDROID_APP_ID)" | sed 's/[.]/\\./g'); \
		unzip -p "$(ANDROID_AAB)" base/manifest/AndroidManifest.xml | strings \
		| grep -qE "^$$id_re([^A-Za-z0-9._]|$$)" \
		|| { echo "Error: $(ANDROID_AAB) does not carry $(ANDROID_APP_ID) — rebuild with 'make android-bundle'"; exit 1; }
	@$(ANDROID_JAVA_HOME)/bin/jarsigner -verify "$(ANDROID_AAB)" >/dev/null \
		|| { echo "Error: $(ANDROID_AAB) is not signed"; exit 1; }
	@echo "$(ANDROID_AAB)"
	@echo "  id:      $(ANDROID_APP_ID)"
	@echo "  version: $$(grep '^VERSION_NAME=' $(ANDROID_DIR)/version.properties | cut -d= -f2) ($$(grep '^VERSION_CODE=' $(ANDROID_DIR)/version.properties | cut -d= -f2))"
	@echo "  signed:  yes"

# TRACK=internal|alpha|beta|production, ROLLOUT=0.1 stages a production release.
android-publish: ## Upload the AAB to Play (TRACK=internal by default)
	$(call require_var,HEARTH_APPLICATION_ID,$(HEARTH_APPLICATION_ID))
	$(call require_var,PLAY_SERVICE_ACCOUNT_JSON,$(PLAY_SERVICE_ACCOUNT_JSON))
	@$(MAKE) android-verify
	cd $(MOBILE_DIR) && HEARTH_APPLICATION_ID=$(ANDROID_APP_ID) \
		SUPPLY_JSON_KEY=$(PLAY_SERVICE_ACCOUNT_JSON) \
		bundle exec fastlane android upload \
		aab:$(abspath $(ANDROID_AAB)) mapping:$(abspath $(ANDROID_MAPPING)) \
		track:$(or $(TRACK),internal) $(if $(ROLLOUT),rollout:$(ROLLOUT),)

android-listing: ## Upload the Play store listing (mobile/fastlane/metadata/android): texts and graphics, no build
	$(call require_var,HEARTH_APPLICATION_ID,$(HEARTH_APPLICATION_ID))
	$(call require_var,PLAY_SERVICE_ACCOUNT_JSON,$(PLAY_SERVICE_ACCOUNT_JSON))
	cd $(MOBILE_DIR) && HEARTH_APPLICATION_ID=$(ANDROID_APP_ID) \
		SUPPLY_JSON_KEY=$(PLAY_SERVICE_ACCOUNT_JSON) \
		bundle exec fastlane android listing

IOS_ARCHIVE := $(IOS_DIR)/build/Hearth.xcarchive
IOS_IPA_DIR := $(IOS_DIR)/build/ipa
IOS_IPA := $(IOS_IPA_DIR)/Hearth.ipa

IOS_ASC_ENV = HEARTH_APPLICATION_ID=$(HEARTH_APPLICATION_ID) \
	ASC_KEY_ID=$(ASC_KEY_ID) ASC_ISSUER_ID=$(ASC_ISSUER_ID) ASC_KEY_PATH=$(ASC_KEY_PATH)

# Lets xcodebuild create the distribution profile itself on a machine that has never signed this
# app — a fresh CI runner, or your Mac the first time. Without a key it falls back to whatever
# Xcode has cached, which is nothing on a runner.
IOS_AUTH_ARGS = $(if $(ASC_KEY_PATH),-authenticationKeyPath "$(abspath $(ASC_KEY_PATH))" \
	-authenticationKeyID $(ASC_KEY_ID) -authenticationKeyIssuerID $(ASC_ISSUER_ID),)

# Credentials are checked before `mobile-assets`, so a missing variable costs a message rather than
# an Xcode archive. Mirrors _android-release-ready.
_ios-release-ready:
	$(call require_macos,ios release)
	$(call require_var,HEARTH_APPLICATION_ID,$(HEARTH_APPLICATION_ID))
	$(call require_var,HEARTH_SOURCE_URL,$(HEARTH_SOURCE_URL))
	$(call require_var,APPLE_TEAM_ID,$(APPLE_TEAM_ID))
	@case "$(HEARTH_APPLICATION_ID)" in example.*) \
		echo "Error: the placeholder id $(HEARTH_APPLICATION_ID) cannot be published. Set HEARTH_APPLICATION_ID."; exit 1;; esac

# With a named profile (CI) the archive is signed with it and the Apple Distribution certificate
# already in the keychain. Automatic signing there has Xcode make a new Apple Development
# certificate on every fresh runner, until the account has as many as Apple allows and the archive
# fails with "Choose a certificate to revoke".
IOS_ARCHIVE_SIGNING = $(if $(IOS_EXPORT_PROFILE),CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Apple Distribution" \
	PROVISIONING_PROFILE_SPECIFIER="$(IOS_EXPORT_PROFILE)",$(IOS_AUTH_ARGS) -allowProvisioningUpdates)

ios-archive: _ios-release-ready mobile-assets ios-generate ## Archive the app for distribution (macOS)
	xcodebuild archive -project $(IOS_DIR)/Hearth.xcodeproj -scheme Hearth \
		-destination "generic/platform=iOS" -archivePath $(IOS_ARCHIVE) \
		PRODUCT_BUNDLE_IDENTIFIER=$(HEARTH_APPLICATION_ID) DEVELOPMENT_TEAM=$(APPLE_TEAM_ID) \
		$(IOS_CLOUD_SETTINGS) $(IOS_ARCHIVE_SIGNING)

# ExportOptions.plist is written here, not committed: its teamID is an account identifier.
ios-ipa: ios-archive ## Export a signed .ipa from the archive, then verify it (macOS)
	@sed 's/__TEAM_ID__/$(APPLE_TEAM_ID)/' $(IOS_DIR)/ExportOptions.plist.example > $(IOS_DIR)/ExportOptions.plist
	@# Automatic export signing asks Apple for a cloud-managed certificate, which only an Admin API
	@# key may use. A named profile keeps the key at App Manager.
	@if [ -n "$(IOS_EXPORT_PROFILE)" ]; then \
		pb() { /usr/libexec/PlistBuddy -c "$$1" $(IOS_DIR)/ExportOptions.plist; }; \
		pb "Set :signingStyle manual" && pb "Add :signingCertificate string Apple Distribution" && \
		pb "Add :provisioningProfiles dict" && \
		pb "Add :provisioningProfiles:$(HEARTH_APPLICATION_ID) string $(IOS_EXPORT_PROFILE)"; \
	fi
	xcodebuild -exportArchive -archivePath $(IOS_ARCHIVE) \
		-exportOptionsPlist $(IOS_DIR)/ExportOptions.plist -exportPath $(IOS_IPA_DIR) \
		$(if $(IOS_EXPORT_PROFILE),,$(IOS_AUTH_ARGS) -allowProvisioningUpdates)
	@$(MAKE) ios-verify

ios-verify: ## Check the built .ipa before it goes anywhere near App Store Connect (macOS)
	$(call require_macos,ios-verify)
	@test -f "$(IOS_IPA)" || { echo "Error: no .ipa at $(IOS_IPA) — run 'make ios-ipa'"; exit 1; }
	@work=$$(mktemp -d); trap 'rm -rf "$$work"' EXIT; \
		unzip -q -o "$(IOS_IPA)" -d "$$work" || { echo "Error: $(IOS_IPA) is not a readable .ipa"; exit 1; }; \
		app=$$(ls -d "$$work"/Payload/*.app 2>/dev/null | head -1); \
		test -n "$$app" || { echo "Error: no Payload/*.app inside $(IOS_IPA)"; exit 1; }; \
		id=$$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$$app/Info.plist"); \
		version=$$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$$app/Info.plist"); \
		build=$$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$$app/Info.plist"); \
		compliance=$$(/usr/libexec/PlistBuddy -c "Print :ITSAppUsesNonExemptEncryption" "$$app/Info.plist" 2>/dev/null || echo missing); \
		drive=$$(/usr/libexec/PlistBuddy -c "Print :HearthGoogleClientID" "$$app/Info.plist" 2>/dev/null); \
		: "read from the artifact, not from the variable: a stale .ipa from an earlier build would"; \
		: "otherwise pass and be uploaded to the wrong listing"; \
		test "$$id" = "$(HEARTH_APPLICATION_ID)" \
			|| { echo "Error: $(IOS_IPA) carries $$id, not $(HEARTH_APPLICATION_ID) — rebuild with 'make ios-ipa'"; exit 1; }; \
		: "a build without the string catalogue shows raw keys, and one without the kb finds nothing"; \
		test -f "$$app/I18n/en.json" && test -f "$$app/kb.json" \
			|| { echo "Error: strings or kb.json missing from the bundle — 'make mobile-assets' did not run"; exit 1; }; \
		test -f "$$app/PrivacyInfo.xcprivacy" \
			|| { echo "Error: PrivacyInfo.xcprivacy is missing — the upload would be rejected by email hours later (ITMS-91053)"; exit 1; }; \
		: "without this key every TestFlight build waits on the export-compliance questionnaire"; \
		test "$$compliance" = "false" \
			|| { echo "Error: ITSAppUsesNonExemptEncryption is $$compliance, expected false"; exit 1; }; \
		codesign --verify --deep --strict "$$app" \
			|| { echo "Error: $$app is not validly signed"; exit 1; }; \
		test -f "$$app/embedded.mobileprovision" \
			|| { echo "Error: no provisioning profile in the bundle"; exit 1; }; \
		echo "$(IOS_IPA)"; \
		echo "  id:      $$id"; \
		echo "  version: $$version ($$build)"; \
		echo "  signed:  yes"; \
		echo "  web app: bundled"; \
		: "status only: the id is an account identifier and this output lands in a public CI log"; \
		case "$$drive" in *.apps.googleusercontent.com) echo "  google drive: on";; \
			*) echo "  google drive: off (HEARTH_GOOGLE_IOS_CLIENT_ID not set)";; esac

ios-testflight: ## Upload the verified .ipa to TestFlight (macOS)
	$(call require_macos,ios-testflight)
	$(call require_var,ASC_KEY_ID,$(ASC_KEY_ID))
	$(call require_var,ASC_ISSUER_ID,$(ASC_ISSUER_ID))
	$(call require_var,ASC_KEY_PATH,$(ASC_KEY_PATH))
	@$(MAKE) ios-verify
	cd $(MOBILE_DIR) && $(IOS_ASC_ENV) \
		bundle exec fastlane ios upload_build ipa:$(abspath $(IOS_IPA)) $(if $(NOTES),changelog:"$(NOTES)",)

# The version of record, from the checkout: the build submitted is the one this commit uploaded.
IOS_PROJECT_VERSION = $(shell sed -n 's/^ *$(1): *"\{0,1\}\([^"]*\)"\{0,1\}$$/\1/p' $(IOS_DIR)/project.yml | head -1)

# RELEASE=auto releases as soon as Apple approves; the default waits for a click in the Console.
ios-submit: ## Submit the uploaded build for App Store review (RELEASE=manual|auto)
	$(call require_var,ASC_KEY_ID,$(ASC_KEY_ID))
	$(call require_var,ASC_ISSUER_ID,$(ASC_ISSUER_ID))
	$(call require_var,ASC_KEY_PATH,$(ASC_KEY_PATH))
	cd $(MOBILE_DIR) && $(IOS_ASC_ENV) bundle exec fastlane ios submit \
		version:$(call IOS_PROJECT_VERSION,MARKETING_VERSION) \
		build:$(call IOS_PROJECT_VERSION,CURRENT_PROJECT_VERSION) release:$(or $(RELEASE),manual)

ios-testflight-status: ## Show the newest build App Store Connect has for this app
	$(call require_var,ASC_KEY_ID,$(ASC_KEY_ID))
	$(call require_var,ASC_ISSUER_ID,$(ASC_ISSUER_ID))
	$(call require_var,ASC_KEY_PATH,$(ASC_KEY_PATH))
	cd $(MOBILE_DIR) && $(IOS_ASC_ENV) bundle exec fastlane ios status

mobile-secrets: ## Show which publishing inputs are set (names and status only, never values)
	@echo "Publishing inputs (docs/runbook/store-release.md). Values live in .env.local, never in git."
	@printf '  %-28s %s\n' "HEARTH_APPLICATION_ID" "$(if $(HEARTH_APPLICATION_ID),set,MISSING - using placeholder $(ANDROID_APP_ID))"
	@printf '  %-28s %s\n' "ANDROID_KEYSTORE_PATH" "$(if $(wildcard $(ANDROID_KEYSTORE_PATH)),found at $(ANDROID_KEYSTORE_PATH),MISSING - run make android-keystore)"
	@printf '  %-28s %s\n' "ANDROID_KEYSTORE_PASSWORD" "$(if $(ANDROID_KEYSTORE_PASSWORD),set,MISSING)"
	@printf '  %-28s %s\n' "ANDROID_KEY_ALIAS" "$(ANDROID_KEY_ALIAS)"
	@printf '  %-28s %s\n' "PLAY_SERVICE_ACCOUNT_JSON" "$(if $(wildcard $(PLAY_SERVICE_ACCOUNT_JSON)),found,MISSING - Play uploads unavailable)"
	@printf '  %-28s %s\n' "APPLE_TEAM_ID" "$(if $(APPLE_TEAM_ID),set,MISSING)"
	@printf '  %-28s %s\n' "ASC_KEY_ID" "$(if $(ASC_KEY_ID),set,MISSING)"
	@printf '  %-28s %s\n' "ASC_ISSUER_ID" "$(if $(ASC_ISSUER_ID),set,MISSING)"
	@printf '  %-28s %s\n' "ASC_KEY_PATH" "$(if $(wildcard $(ASC_KEY_PATH)),found,MISSING - TestFlight uploads unavailable)"
	@printf '  %-28s %s\n' "HEARTH_GOOGLE_DRIVE" "$(if $(filter 1,$(HEARTH_GOOGLE_DRIVE)),on,off - no Google Drive button on Android)"
	@printf '  %-28s %s\n' "HEARTH_GOOGLE_IOS_CLIENT_ID" "$(if $(HEARTH_GOOGLE_IOS_CLIENT_ID),set,MISSING - no Google Drive button on iOS)"
	@printf '  %-28s %s\n' "HEARTH_DROPBOX_APP_KEY" "$(if $(HEARTH_DROPBOX_APP_KEY),set,MISSING - no Dropbox button)"
	@printf '  %-28s %s\n' "HEARTH_SOURCE_URL" "$(if $(HEARTH_SOURCE_URL),set,MISSING - store builds refuse to build)"

# Dev servers
# ===========
# Ported from ../sentio/Makefile: pidfiles under .dev/, stop by pidfile *and* by port, never touch
# a process whose cwd is another checkout.
DEV_DIR := .dev
FRONTEND_PID_FILE := $(DEV_DIR)/frontend.pid
FRONTEND_LOG := $(DEV_DIR)/frontend.log
# 5180, not Vite's 5173: ../sentio is a PWA on localhost:5173 and its service worker would serve
# sentio's cached shell instead of Hearth. Service-worker scope is per origin, so use a distinct port.
FRONTEND_PORT ?= 5180
FRONTEND_URL := http://localhost:$(FRONTEND_PORT)

define stop_service
	@pids=""; \
	if [ -f $(1) ]; then \
		p="$$(cat $(1) 2>/dev/null)"; \
		if [ -n "$$p" ] && kill -0 $$p 2>/dev/null; then pids="$$p"; fi; \
	fi; \
	for p in $$(lsof -a -u$$(id -un) -ti tcp:$(2) -sTCP:LISTEN 2>/dev/null); do \
		case " $$pids " in *" $$p "*) continue;; esac; \
		cwd="$$(readlink /proc/$$p/cwd 2>/dev/null)"; \
		if [ -n "$$cwd" ] && [ "$$cwd" != "$(CURDIR)" ] && [ "$$cwd" = "$${cwd#$(CURDIR)/}" ]; then \
			echo "$(3): PID $$p holds port $(2) but runs outside this repo ($$cwd) — leaving it alone"; \
			continue; \
		fi; \
		pids="$$pids $$p"; \
	done; \
	if [ -z "$$pids" ]; then \
		echo "$(3) not running."; \
		rm -f $(1); \
	else \
		for p in $$pids; do \
			echo "$(3): stopping PID $$p ($$(ps -o args= -p $$p 2>/dev/null | cut -c1-60))"; \
			kill -TERM $$p 2>/dev/null || true; \
		done; \
		alive="$$pids"; \
		for i in $$(seq 1 20); do \
			rem=""; \
			for p in $$alive; do if kill -0 $$p 2>/dev/null; then rem="$$rem $$p"; fi; done; \
			alive="$$rem"; \
			if [ -z "$$alive" ]; then break; fi; \
			sleep 0.5; \
		done; \
		if [ -n "$$alive" ]; then \
			echo "$(3): still alive after SIGTERM ($$alive) — sending SIGKILL"; \
			for p in $$alive; do kill -KILL $$p 2>/dev/null || true; done; \
			sleep 1; \
			rem=""; \
			for p in $$alive; do if kill -0 $$p 2>/dev/null; then rem="$$rem $$p"; fi; done; \
			alive="$$rem"; \
		fi; \
		rm -f $(1); \
		if [ -n "$$alive" ]; then echo "$(3): FAILED to stop$$alive"; exit 1; fi; \
		echo "$(3) stopped."; \
	fi
endef

define start_check
	@ok=0; \
	for i in $$(seq 1 60); do \
		if curl -sf $(2) >/dev/null 2>&1; then ok=1; break; fi; \
		if ! kill -0 $$(cat $(1)) 2>/dev/null; then break; fi; \
		sleep 0.5; \
	done; \
	if [ $$ok -ne 1 ] || ! kill -0 $$(cat $(1)) 2>/dev/null; then \
		echo ""; \
		echo "$(4) failed to start — last lines of $(3):"; \
		tail -20 $(3); \
		rm -f $(1); \
		exit 1; \
	fi
endef

dev: ## Start the frontend in the background and open the app (restarts if already running)
	@if [ ! -x "$(FRONTEND_DIR)/node_modules/.bin/vite" ]; then \
		echo "Error: frontend dependencies not installed — run 'make frontend-install' first"; exit 1; \
	fi
	@echo "Stopping anything already running..."
	$(call stop_service,$(FRONTEND_PID_FILE),$(FRONTEND_PORT),Frontend)
	@mkdir -p $(DEV_DIR)
	@echo "Starting frontend on :$(FRONTEND_PORT)..."
	@( cd $(FRONTEND_DIR) && exec ./node_modules/.bin/vite --port $(FRONTEND_PORT) --strictPort ) > $(FRONTEND_LOG) 2>&1 & echo $$! > $(FRONTEND_PID_FILE)
	$(call start_check,$(FRONTEND_PID_FILE),$(FRONTEND_URL),$(FRONTEND_LOG),Frontend)
	@echo ""
	@echo "Frontend: $(FRONTEND_URL)  (PID $$(cat $(FRONTEND_PID_FILE)), log: $(FRONTEND_LOG))"
	@(xdg-open $(FRONTEND_URL) >/dev/null 2>&1 &) || (open $(FRONTEND_URL) >/dev/null 2>&1 &) || echo "Open $(FRONTEND_URL) in your browser."
	@echo "Run 'make dev-stop' to stop both."

dev-stop: ## Stop the frontend dev server (by pidfile and by listening port)
	$(call stop_service,$(FRONTEND_PID_FILE),$(FRONTEND_PORT),Frontend)

dev-status: ## Show what the dev pidfile claims and what actually holds the dev port
	@printf 'Frontend (:%s)\n' "$(FRONTEND_PORT)"
	@printf '  pidfile: %s\n' "$$(if [ -f $(FRONTEND_PID_FILE) ]; then p=$$(cat $(FRONTEND_PID_FILE)); if kill -0 $$p 2>/dev/null; then echo "$$p (alive)"; else echo "$$p (dead — stale)"; fi; else echo "none"; fi)"
	@printf '  port:    %s\n' "$$(lsof -a -u$$(id -un) -ti tcp:$(FRONTEND_PORT) -sTCP:LISTEN 2>/dev/null | tr '\n' ' ' | sed 's/ $$//;s/^$$/free/')"
