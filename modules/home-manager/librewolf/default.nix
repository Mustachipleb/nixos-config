{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.drlg.librewolf;
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  # macOS 27+ restricts unsigned builds to a bundle-specific data directory, and
  # nixpkgs' LibreWolf bundle uses `org.nixos.librewolf`.
  configPath = if isDarwin then "Library/Application Support/org.nixos.librewolf" else ".librewolf";
  lock-false = {
    Value = false;
    Status = "locked";
  };
  lock-true = {
    Value = true;
    Status = "locked";
  };
in
{
  options.drlg.librewolf = {
    enable = lib.mkEnableOption "LibreWolf configuration";

    profilePath = lib.mkOption {
      type = lib.types.str;
      default = "x1shak01.default";
      description = "Profile directory name under the LibreWolf Profiles directory.";
    };

  };

  config = lib.mkIf cfg.enable {
    programs.firefox = {
      enable = true;
      package = pkgs.librewolf;
      configPath = configPath;
      darwinDefaultsId = if isDarwin then "org.nixos.librewolf" else null;
      policies = {
        AppAutoUpdate = false;
        BackgroundAppUpdate = false;
        DisableTelemetry = true;
        DisableFirefoxStudies = true;
        EnableTrackingProtection = {
          Value = true;
          Locked = true;
          Cryptomining = true;
          Fingerprinting = true;
          EmailTracking = true;
        };
        EncryptedMediaExtensions = {
          Enabled = true;
          Locked = true;
        };
        DisableBuiltinPDFViewer = true; # Considered a security liability
        OfferToSaveLogins = false;
        DisableFormHistory = true;
        HardwareAcceleration = true; # Exposes points for fingerprinting, but performance improves
        DisableSetDesktopBackground = true;
        DisableProfileRefresh = true;
        DisableProfileImport = true;
        DisablePocket = true;
        DisableFirefoxAccounts = true;
        DisableAccounts = false;
        PasswordManagerEnabled = false;
        DisableFirefoxScreenshots = true;
        DontCheckDefaultBrowser = true;
        DisplayBookmarksToolbar = "always";
        SearchBar = "unified";
        Preferences = {
          "cookiebanners.service.mode.privateBrowsing" = 2; # Block cookie banners in private browsing
          "cookiebanners.service.mode" = 2; # Block cookie banners
          "privacy.donottrackheader.enabled" = true;
          "privacy.fingerprintingProtection" = true;
          "privacy.resistFingerprinting" = true;
          "privacy.trackingprotection.emailtracking.enabled" = true;
          "privacy.trackingprotection.enabled" = true;
          "privacy.trackingprotection.fingerprinting.enabled" = true;
          "privacy.trackingprotection.socialtracking.enabled" = true;
          "browser.contentblocking.category" = {
            Value = "strict";
            Status = "locked";
          };
          "extensions.pocket.enabled" = lock-false;
          "extensions.screenshots.disabled" = lock-true;
          "browser.topsites.contile.enabled" = lock-false;
          "browser.formfill.enable" = lock-false;
          "browser.search.suggest.enabled" = lock-true;
          "browser.search.suggest.enabled.private" = lock-true;
          "browser.urlbar.suggest.searches" = lock-false;
          "browser.urlbar.showSearchSuggestionsFirst" = lock-true;
          "browser.newtabpage.activity-stream.feeds.section.topstories" = lock-false;
          "browser.newtabpage.activity-stream.feeds.snippets" = lock-false;
          "browser.newtabpage.activity-stream.section.highlights.includePocket" = lock-false;
          "browser.newtabpage.activity-stream.section.highlights.includeBookmarks" = lock-false;
          "browser.newtabpage.activity-stream.section.highlights.includeDownloads" = lock-false;
          "browser.newtabpage.activity-stream.section.highlights.includeVisited" = lock-false;
          "browser.newtabpage.activity-stream.showSponsored" = lock-false;
          "browser.newtabpage.activity-stream.system.showSponsored" = lock-false;
          "browser.newtabpage.activity-stream.showSponsoredTopSites" = lock-false;
          "browser.policies.runOncePerModification.setDefaultSearchEngine" = "Kagi";
          "sidebar.verticalTabs" = lock-true;
        };

        ExtensionUpdate = false;

        # Use `nix run github:tupakkatapa/mozid -- [url-to-addon]` to get extension ID.
        ExtensionSettings = {
          "*" = {
            installation_mode = "blocked";
            blocked_install_message = "Add to nix config instead.";
          };
          "uBlock0@raymondhill.net" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
            installation_mode = "force_installed";
          };
          # Bitwarden
          "{446900e4-71c2-419f-a6a7-df9c091e268b}" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/bitwarden-password-manager/latest.xpi";
            installation_mode = "force_installed";
          };
          "search@kagi.com" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/kagi-search-for-firefox/latest.xpi";
            installation_mode = "force_installed";
          };
          "addon@darkreader.org" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/darkreader/latest.xpi";
            installation_mode = "force_installed";
          };
          "deArrow@ajay.app" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/dearrow/latest.xpi";
            installation_mode = "force_installed";
          };
          "sponsorBlocker@ajay.app" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/sponsorblock/latest.xpi";
            installation_mode = "force_installed";
          };
          "enhancerforyoutube@maximerf.addons.mozilla.org" = {
            install_url = "https://www.mrfdev.com/downloads/enhancer_for_youtube-2.0.130.1.xpi";
            installation_mode = "force_installed";
          };
          "FirefoxColor@mozilla.com" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/file/3643624/firefox_color-2.1.7.xpi";
            installation_mode = "force_installed";
          };
          "myallychou@gmail.com" = {
            install_url = "https://addons.mozilla.org/firefox/downloads/file/4733035/youtube_recommended_videos-1.6.9.xpi";
            installation_mode = "force_installed";
          };
        };

        PDFjs = {
          Enabled = false;
          EnablePermissions = false;
        };
        Handlers = {
          mimeTypes."application/pdf".action = "saveToDisk";
        };
        extensions = {
          pdf = {
            action = "useHelperApp";
            ask = true;
            handlers = [
              (
                if isDarwin then
                  {
                    name = "Preview";
                    path = "/System/Applications/Preview.app/Contents/MacOS/Preview";
                  }
                else
                  {
                    name = "GNOME Document Viewer";
                    path = "${pkgs.evince}/bin/evince";
                  }
              )
            ];
          };
        };

        PromptForDownloadLocation = true;
        StartDownloadsInTempDirectory = true;

        UserMessaging = {
          ExtensionRecommendations = false; # Don’t recommend extensions while the user is visiting web pages
          FeatureRecommendations = false; # Don’t recommend browser features
          Locked = true; # Prevent the user from changing user messaging preferences
          MoreFromMozilla = false; # Don’t show the “More from Mozilla” section in Preferences
          SkipOnboarding = true; # Don’t show onboarding messages on the new tab page
          UrlbarInterventions = false; # Don’t offer suggestions in the URL bar
          WhatsNew = false; # Remove the “What’s New” icon and menuitem
        };
        UseSystemPrintDialog = true;

        SearchEngines = {
          PreventInstalls = true;
          Add = [
            {
              Name = "Kagi";
              URLTemplate = "https://kagi.com/search?q={searchTerms}";
              Method = "GET";
              IconURL = "https://kagi.com/favicon.ico";
              SuggestURLTemplate = "https://kagi.com/api/autosuggest?q={searchTerms}";
            }
          ];
          Remove = [
            "Amazon.com"
            "Bing"
            "Google"
            "DuckDuckGo"
            "MetaGer"
            "Mojeek"
            "Searx Belgium"
            "Startpage"
          ];
          Default = "Kagi";
        };

        ClearOnShutdown = {
          BrowsingHistoryAndDownloads = false;
          CookiesAndStorage = true;
          Cache = true;
          FormData = true;
          SiteSettings = false;
          Exceptions = [
            "https://youtu.be"
            "https://youtube.com"
            "https://www.youtube.com"
            "https://dragonlegion.be"
            "https://www.dragonlegion.be"
            "https://watch.dragonlegion.be"
            "https://request.dragonlegion.be"
            "https://homeassistant.dragonlegion.be"
            "https://auth.dragonlegion.be"
          ];
        };
      };

      profiles = {
        default = {
          id = 0;
          name = "default";
          path = cfg.profilePath;
          isDefault = true;
          bookmarks = {
            force = true;
            settings = import ./bookmarks.nix;
          };
          settings = {
            "browser.startup.homepage" = "https://kagi.com/";
            "browser.search.defaultenginename" = "Kagi";
            "browser.search.order.1" = "Kagi";

            # Backup
            "browser.backup.location" = "${config.home.homeDirectory}/${configPath}/Restore LibreWolf";
            "browser.backup.scheduled.enabled" = true;

            "devtools.everOpened" = true;
            "font.name.monospace.x-western" = "Fira Code";
            "font.size.monospace.x-western" = 16;

            # Toolbar and tab layout (vertical tabs)
            "sidebar.verticalTabs" = true;
            "sidebar.main.tools" = "history,{446900e4-71c2-419f-a6a7-df9c091e268b}";
            "browser.uiCustomization.state" =
              ''{"placements":{"widget-overflow-fixed-list":[],"unified-extensions-area":["dearrow_ajay_app-browser-action","sponsorblocker_ajay_app-browser-action","search_kagi_com-browser-action","myallychou_gmail_com-browser-action","enhancerforyoutube_maximerf_addons_mozilla_org-browser-action","_58204f8b-01c2-4bbc-98f8-9a90458fd9ef_-browser-action","firefoxcolor_mozilla_com-browser-action"],"nav-bar":["sidebar-button","back-button","forward-button","stop-reload-button","customizableui-special-spring1","vertical-spacer","urlbar-container","customizableui-special-spring2","downloads-button","fxa-toolbar-menu-button","unified-extensions-button","ublock0_raymondhill_net-browser-action","_446900e4-71c2-419f-a6a7-df9c091e268b_-browser-action","addon_darkreader_org-browser-action","addon_simplelogin-browser-action","alltabs-button","reset-pbm-toolbar-button","fire-button"],"toolbar-menubar":["menubar-items"],"TabsToolbar":[],"vertical-tabs":["tabbrowser-tabs"],"PersonalToolbar":["personal-bookmarks"]},"seen":["developer-button","screenshot-button","ublock0_raymondhill_net-browser-action","_446900e4-71c2-419f-a6a7-df9c091e268b_-browser-action","search_kagi_com-browser-action","addon_darkreader_org-browser-action","myallychou_gmail_com-browser-action","dearrow_ajay_app-browser-action","sponsorblocker_ajay_app-browser-action","enhancerforyoutube_maximerf_addons_mozilla_org-browser-action","_58204f8b-01c2-4bbc-98f8-9a90458fd9ef_-browser-action","addon_simplelogin-browser-action","reset-pbm-toolbar-button","firefoxcolor_mozilla_com-browser-action"],"dirtyAreaCache":["nav-bar","vertical-tabs","toolbar-menubar","TabsToolbar","PersonalToolbar","unified-extensions-area"],"currentVersion":28,"newElementCount":2}'';
            "browser.uiCustomization.horizontalTabstrip" =
              ''["tabbrowser-tabs","new-tab-button","spring","alltabs-button"]'';
            "browser.uiCustomization.horizontalTabsBackup" =
              ''{"placements":{"widget-overflow-fixed-list":[],"unified-extensions-area":["dearrow_ajay_app-browser-action","sponsorblocker_ajay_app-browser-action","search_kagi_com-browser-action","myallychou_gmail_com-browser-action","enhancerforyoutube_maximerf_addons_mozilla_org-browser-action","_58204f8b-01c2-4bbc-98f8-9a90458fd9ef_-browser-action"],"nav-bar":["sidebar-button","back-button","forward-button","stop-reload-button","customizableui-special-spring1","vertical-spacer","urlbar-container","customizableui-special-spring2","downloads-button","fxa-toolbar-menu-button","unified-extensions-button","ublock0_raymondhill_net-browser-action","_446900e4-71c2-419f-a6a7-df9c091e268b_-browser-action","addon_darkreader_org-browser-action","addon_simplelogin-browser-action"],"toolbar-menubar":["menubar-items"],"TabsToolbar":["tabbrowser-tabs","new-tab-button","alltabs-button"],"vertical-tabs":[],"PersonalToolbar":["personal-bookmarks"]},"seen":["developer-button","screenshot-button","ublock0_raymondhill_net-browser-action","_446900e4-71c2-419f-a6a7-df9c091e268b_-browser-action","search_kagi_com-browser-action","addon_darkreader_org-browser-action","myallychou_gmail_com-browser-action","dearrow_ajay_app-browser-action","sponsorblocker_ajay_app-browser-action","enhancerforyoutube_maximerf_addons_mozilla_org-browser-action","_58204f8b-01c2-4bbc-98f8-9a90458fd9ef_-browser-action","addon_simplelogin-browser-action"],"dirtyAreaCache":["nav-bar","vertical-tabs","toolbar-menubar","TabsToolbar","PersonalToolbar","unified-extensions-area"],"currentVersion":23,"newElementCount":2}'';
            "browser.uiCustomization.navBarWhenVerticalTabs" =
              ''["sidebar-button","back-button","forward-button","stop-reload-button","customizableui-special-spring1","vertical-spacer","urlbar-container","customizableui-special-spring2","downloads-button","fxa-toolbar-menu-button","unified-extensions-button","ublock0_raymondhill_net-browser-action","_446900e4-71c2-419f-a6a7-df9c091e268b_-browser-action","addon_darkreader_org-browser-action","addon_simplelogin-browser-action","alltabs-button"]'';
          };
        };
      };
    };

    xdg.mimeApps = lib.mkIf (!isDarwin) {
      defaultApplications = {
        "text/html" = "librewolf.desktop";
        "x-scheme-handler/http" = "librewolf.desktop";
        "x-scheme-handler/https" = "librewolf.desktop";
        "x-scheme-handler/about" = "librewolf.desktop";
        "x-scheme-handler/unknown" = "librewolf.desktop";
      };
    };
  };
}
