pragma Singleton
import QtQuick
import Quickshell

// One panel turning into the next (Style.motionFromSource): opening a card
// while another one is open doesn't close that one into its island and
// grow the new one out of its own; the open card's shape carries straight
// on into the new card's, the content changing on the way.
//
//   whatever opens a panel:   MorphSwap.begin(); <close the others>; <open>; MorphSwap.end()
//   a card closed in between  holds its shape (its content goes) and waits
//                             here as `holders[screen]`, for a moment
//   the new card, opening     takes it over: starts from its shape (shape()),
//                             and once it's on screen tells it to go (handOver())
// A card nobody takes over in time closes the usual way. Each screen on its
// own: a card only turns into one on the same screen. Plain QtQuick (with
// Style), so MorphCard (common/) and the notification center can both use it.
Singleton {
    id: root

    // True between begin() and end(): a card that closes now holds.
    property bool switching: false
    // The holding card on each screen: screen name → the card (anything with
    // shape(item) and handOver()).
    property var holders: ({})

    function begin() {
        switching = Style.motionFromSource;
        // (Should something go wrong before end(), it still ends.)
        if (switching)
            Qt.callLater(end);
    }
    function end() {
        switching = false;
    }

    function hold(screen, card) {
        const h = Object.assign({}, holders);
        h[screen] = card;
        holders = h;
    }
    function drop(screen, card) {
        if (holders[screen] !== card)
            return;
        const h = Object.assign({}, holders);
        delete h[screen];
        holders = h;
    }
    // The card holding on this screen (taken: nobody else gets it), or null.
    function take(screen, taker) {
        const card = holders[screen] ?? null;
        if (!card || card === taker)
            return null;
        drop(screen, card);
        return card;
    }
}
