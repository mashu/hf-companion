import Toybox.Lang;
import Toybox.WatchUi;

// START/ENTER or a screen tap refreshes the propagation screen. On Fenix
// (AMOLED and colour MIP), a horizontal swipe or page button switches to the
// Morse table. Instinct 2/2X stay on propagation only. MENU toggles
// diagnostics. BACK exits normally.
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

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        _view.refresh();
        return true;
    }

    function onMenu() as Boolean {
        _view.toggleDiagnostics();
        return true;
    }

    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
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
