io.include("Nasal/reposition.nas");

var _addon_version = nil;

var main = func(addon) {
    _addon_version = addon.version.str();
    logprint(LOG_INFO, addon.name, " Add-on initialized from path ", addon.basePath);
};

var unload = func(addon) {
    logprint(LOG_INFO, addon.name, " Add-on unloaded");
};
