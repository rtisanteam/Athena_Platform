// rtisan-ux.js: the behaviour every Rtisan portal shares (with rtisan-ux.css). 27 Nov 2026: a second, sideways scroll bar at the
// TOP of every table wider than its box (.mud-table-container), kept in step with the one at the bottom, so the columns to the
// right can be reached without scrolling down.
(function () {
    function attach(box) {
        if (box.dataset.topScroll) return;
        box.dataset.topScroll = "1";
        var bar = document.createElement("div");
        bar.className = "rt-topscroll";
        var inner = document.createElement("div");
        bar.appendChild(inner);
        box.parentNode.insertBefore(bar, box);
        // each follows the other; once they are level neither moves again, so they do not chase each other
        bar.addEventListener("scroll", function () { if (box.scrollLeft !== bar.scrollLeft) box.scrollLeft = bar.scrollLeft; });
        box.addEventListener("scroll", function () { if (bar.scrollLeft !== box.scrollLeft) bar.scrollLeft = box.scrollLeft; });
        function size() {
            inner.style.width = box.scrollWidth + "px";
            bar.style.display = box.scrollWidth > box.clientWidth + 1 ? "block" : "none";
            bar.scrollLeft = box.scrollLeft;
        }
        size();
        if (window.ResizeObserver) {
            var ro = new ResizeObserver(size);
            ro.observe(box);
            if (box.firstElementChild) ro.observe(box.firstElementChild);
        }
        box._topScrollSize = size;
    }
    function scan() {
        document.querySelectorAll(".mud-table-container").forEach(function (b) {
            if (!b.dataset.topScroll) attach(b);
            else if (b._topScrollSize) b._topScrollSize();
            // Blazor may re-render the table without the bar above it: put it back
            if (!(b.previousElementSibling && b.previousElementSibling.classList.contains("rt-topscroll"))) { delete b.dataset.topScroll; attach(b); }
        });
        document.querySelectorAll(".rt-topscroll").forEach(function (bar) {
            var n = bar.nextElementSibling;
            if (!n || !n.classList.contains("mud-table-container")) bar.remove();
        });
    }
    var pending = false;
    new MutationObserver(function () {
        if (pending) return;
        pending = true;
        requestAnimationFrame(function () { pending = false; scan(); });
    }).observe(document.documentElement, { childList: true, subtree: true });
    document.addEventListener("DOMContentLoaded", scan);
})();

// a file made by the portal (e.g. the Excel download of everyone's answers), handed to the browser to save
window.rtisanDownload = function (name, base64, type) {
    const bytes = Uint8Array.from(atob(base64), c => c.charCodeAt(0));
    const url = URL.createObjectURL(new Blob([bytes], { type: type || 'application/octet-stream' }));
    const a = document.createElement('a');
    a.href = url; a.download = name; document.body.appendChild(a); a.click(); a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 10000);
};
