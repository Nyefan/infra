// Appended to config.js by the web image (from /config/custom-config.js). Screen share + audio only.
config.startWithVideoMuted = true;
config.prejoinConfig = config.prejoinConfig || {};
config.prejoinConfig.hideExtraJoinButtons = ['by-phone'];

// config.startWithVideoMuted alone does not keep the camera off. Jitsi reads startWithVideoMuted
// from the user's saved settings (localStorage key 'features/base/settings') before config, and
// those settings default to false; the prejoin screen reads only the saved settings. With the camera
// button removed from the UI there would be no way to turn the camera off, so force the saved value
// to true on every load. config.js runs before app.bundle.min.js builds its store from localStorage.
(function () {
    var key = 'features/base/settings';
    try {
        var settings = JSON.parse(window.localStorage.getItem(key) || '{}') || {};
        settings.startWithVideoMuted = true;
        window.localStorage.setItem(key, JSON.stringify(settings));
    } catch (e) {
        // localStorage unavailable (e.g. blocked third-party storage): nothing to override.
    }
})();
