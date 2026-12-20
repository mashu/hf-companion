import Toybox.Lang;

// Test fixtures. Everything here is annotated (:test), so release builds do
// not include it.
(:test)
module HFFixtures {

    // A fixed "now" (15 Jan 2027) so cache ages in the tests are exact.
    const NOW = 1800000000;

    // The live feed exactly as https://www.hamqsl.com/solarxml.php served it
    // on 20 Dec 2026 (1650 bytes, Content-Type: text/xml;charset=UTF-8).
    const LIVE_FEED =
        "<?xml version=\"1.0\" encoding=\"UTF-8\" ?>\n" +
        "<solar>\n" +
        "\t<solardata>\n" +
        "\t\t<source url=\"http://www.hamqsl.com/solar.html\">N0NBH</source>\n" +
        "\t\t<updated> 20 Dec 2026 2147 GMT</updated>\n" +
        "\t\t<solarflux>84</solarflux>\n" +
        "\t\t<aindex> 5</aindex>\n" +
        "\t\t<kindex> 1</kindex>\n" +
        "\t\t<kindexnt>No Report</kindexnt>\n" +
        "\t\t<xray>A8.6</xray>\n" +
        "\t\t<sunspots>35</sunspots>\n" +
        "\t\t<heliumline> 94.1</heliumline>\n" +
        "\t\t<protonflux>13</protonflux>\n" +
        "\t\t<electonflux>2550</electonflux>\n" +
        "\t\t<aurora> 1</aurora>\n" +
        "\t\t<normalization>1.99</normalization>\n" +
        "\t\t<latdegree>67.5</latdegree>\n" +
        "\t\t<solarwind>421.6</solarwind>\n" +
        "\t\t<magneticfield> -2.7</magneticfield>\n" +
        "\t\t<calculatedconditions>\n" +
        "\t\t\t<band name=\"80m-40m\" time=\"day\">Fair</band>\n" +
        "\t\t\t<band name=\"30m-20m\" time=\"day\">Fair</band>\n" +
        "\t\t\t<band name=\"17m-15m\" time=\"day\">Poor</band>\n" +
        "\t\t\t<band name=\"12m-10m\" time=\"day\">Poor</band>\n" +
        "\t\t\t<band name=\"80m-40m\" time=\"night\">Good</band>\n" +
        "\t\t\t<band name=\"30m-20m\" time=\"night\">Fair</band>\n" +
        "\t\t\t<band name=\"17m-15m\" time=\"night\">Poor</band>\n" +
        "\t\t\t<band name=\"12m-10m\" time=\"night\">Poor</band>\n" +
        "\t\t</calculatedconditions>\n" +
        "\t\t<calculatedvhfconditions>\n" +
        "\t\t\t<phenomenon name=\"vhf-aurora\" location=\"northern_hemi\">Band Closed</phenomenon>\n" +
        "\t\t\t<phenomenon name=\"E-Skip\" location=\"europe\">Band Closed</phenomenon>\n" +
        "\t\t\t<phenomenon name=\"E-Skip\" location=\"north_america\">Band Closed</phenomenon>\n" +
        "\t\t\t<phenomenon name=\"E-Skip\" location=\"europe_6m\">Band Closed</phenomenon>\n" +
        "\t\t\t<phenomenon name=\"E-Skip\" location=\"europe_4m\">Band Closed</phenomenon>\n" +
        "\t\t</calculatedvhfconditions>\n" +
        "\t\t<geomagfield>VR QUIET</geomagfield>\n" +
        "\t\t<signalnoise>S0-S1</signalnoise>\n" +
        "\t\t<fof2></fof2>\n" +
        "\t\t<muffactor></muffactor>\n" +
        "\t\t<muf>NoRpt</muf>\n" +
        "\t</solardata>\n" +
        "</solar>\n";

    // What a firewall or error page returns instead of the feed.
    const HTML_PAGE =
        "<!DOCTYPE html><html><head><title>Access Denied</title></head>" +
        "<body><h1>Blocked</h1></body></html>";

    // Attributes in the other order, upper-case conditions, empty values.
    const VARIANT_FEED =
        "<solar><solardata>\n" +
        "<updated>01 Jan 2027 0000 GMT</updated>\n" +
        "<solarflux> 150 </solarflux>\n" +
        "<sunspots></sunspots>\n" +
        "<kindex>\t4\t</kindex>\n" +
        "<band time=\"day\" name=\"80m-40m\">GOOD</band>\n" +
        "<band time=\"night\" name=\"12m-10m\">poor</band>\n" +
        "<geomagfield>UNSETTLD</geomagfield>\n" +
        "</solardata></solar>\n";

    // The widest values the screen has to hold: three-digit indices, a storm,
    // the longest S/N text and a long timestamp.
    const WIDE_FEED =
        "<solar><solardata>\n" +
        "<updated> 28 Sep 2026 2359 GMT</updated>\n" +
        "<solarflux>345</solarflux>\n" +
        "<aindex>400</aindex>\n" +
        "<kindex>9</kindex>\n" +
        "<sunspots>388</sunspots>\n" +
        "<calculatedconditions>\n" +
        "<band name=\"80m-40m\" time=\"day\">Poor</band>\n" +
        "<band name=\"30m-20m\" time=\"day\">Fair</band>\n" +
        "<band name=\"17m-15m\" time=\"day\">Good</band>\n" +
        "<band name=\"12m-10m\" time=\"day\">Band Closed</band>\n" +
        "<band name=\"80m-40m\" time=\"night\">Good</band>\n" +
        "<band name=\"30m-20m\" time=\"night\">Good</band>\n" +
        "<band name=\"17m-15m\" time=\"night\">Fair</band>\n" +
        "<band name=\"12m-10m\" time=\"night\">Poor</band>\n" +
        "</calculatedconditions>\n" +
        "<geomagfield>MAJ STORM</geomagfield>\n" +
        "<signalnoise>S9-S9+</signalnoise>\n" +
        "</solardata></solar>\n";
}
