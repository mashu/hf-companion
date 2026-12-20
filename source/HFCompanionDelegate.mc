import Toybox.Lang;
import Toybox.WatchUi;

// START/ENTER (the GPS button on Instinct) or a screen tap refreshes the
// propagation screen. On Fenix (AMOLED and colour MIP), a swipe or the page
// buttons switch to the Morse table. Instinct 2/2X stay on propagation only.
// MENU toggles diagnostics. BACK exits normally.
//
// Event parameters are left untyped so the unit tests can call the handlers
// directly without building system event objects.
class HFCompanionDelegate extends WatchUi.BehaviorDelegate {

    var _view;

    function initialize(view) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onSelect() as Boolean {
        _view.refresh();
        return true;
    }

    function onTap(evt) as Boolean {
        _view.refresh();
        return true;
    }

    function onMenu() as Boolean {
        _view.toggleDiagnostics();
        return true;
    }

    function onSwipe(evt) as Boolean {
        _view.toggleScreen();
        return true;
    }

    function onNextPage() as Boolean {
        _view.toggleScreen();
        return true;
    }

    function onPreviousPage() as Boolean {
        _view.toggleScreen();
        return true;
    }
}
