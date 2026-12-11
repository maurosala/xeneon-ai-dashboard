// Illustrator (ExtendScript): opens resources/AppIcon.svg, saves resources/AppIcon.ai
// and exports the 1024 px master PNG. Run by scripts/export-icon.sh, which passes the paths.
#target illustrator
(function () {
    var SVG_PATH = "__SVG__";
    var AI_PATH = "__AI__";
    var PNG_PATH = "__PNG__";
    var FULL_SCALE = 100;

    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
    var doc = app.open(new File(SVG_PATH));

    var pngOptions = new ExportOptionsPNG24();
    pngOptions.artBoardClipping = true;
    pngOptions.transparency = true;
    pngOptions.antiAliasing = true;
    pngOptions.horizontalScale = FULL_SCALE;
    pngOptions.verticalScale = FULL_SCALE;
    doc.exportFile(new File(PNG_PATH), ExportType.PNG24, pngOptions);

    doc.saveAs(new File(AI_PATH), new IllustratorSaveOptions());
    doc.close(SaveOptions.DONOTSAVECHANGES);
})();
