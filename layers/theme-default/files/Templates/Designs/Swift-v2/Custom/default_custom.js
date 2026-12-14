/* default_custom.js — the theme's JavaScript entry point. Ships EMPTY, on purpose.
 *
 * WHAT THIS IS
 * The counterpart of default_custom.css: a file that already exists, is already
 * registered, and is already served, so adding behaviour to a Swift site is an edit
 * and never a create. It is registered from DefaultHeadInclude.cshtml with
 * AddScript(..., true), which puts it after the design package's own scripts
 * and after the document has parsed.
 *
 * WHY IT EXISTS AS A PLACEHOLDER
 * There was no JS entry point in this theme at all. Everything a re-skin has needed
 * so far fell into three shapes, none of which a stylesheet can express:
 *   1. accessibility naming — giving a platform-generated dialog or landmark an
 *      accessible name the template does not expose;
 *   2. rewriting hrefs at runtime — Dynamicweb emits a sitewide <base href>, so a
 *      bare "#section" anchor navigates to the front page instead of scrolling; an
 *      in-page jump strip has to repoint its own links on load;
 *   3. stripping a hard-coded media attribute — the stock video component sets
 *      preload="auto", which downloads whole video files on page load; a
 *      MutationObserver that rewrites it to "none" is the only fix available from
 *      outside the design package (the layout-variant route in Paragraph/ is the
 *      other, and is preferred when the component has a variant slot).
 *
 * THE FILL-IN RECIPE
 *   1. Write your code inside the IIFE below. Keep it dependency-free: this file
 *      loads with `defer` and nothing guarantees a framework is present.
 *   2. Guard every selector. This file runs on EVERY page of the site, including
 *      admin-side previews and the Visual Editor, so a null check is not optional.
 *   3. Prefer a Paragraph layout variant over a runtime DOM rewrite whenever the
 *      component has one — a variant is server-rendered and costs nothing.
 *   4. A customer theme adds its own <brand>_custom.js and registers it from its own
 *      head include, AFTER this one. It does not edit this file.
 *
 * THE NO-MARKER RULE
 * This file must never write a marker string into the page. The design gate scans
 * rendered textContent for placeholder markers (/placeholder/i, "Sample Product NN",
 * stock corporate copy) and fails the publish tier on a hit. A placeholder that
 * announces itself in the DOM is not inert — it is content. The same rule kills the
 * obvious debugging habit: no console banner naming this file, no data-attribute
 * stamped onto <body> to prove the script ran. Proof that it parsed belongs in the
 * gate (a served-200 plus a parse), not in the document.
 *
 * Deliberately empty below this line. An empty IIFE is valid, parses, and renders
 * nothing — which is exactly the contract.
 */
(function () {
    "use strict";

    /* ----------------------------------------------------------------------
     * THE ANCHOR STRIP. Shape 2 from the list above, and the reason that entry
     * is there at all.
     *
     * Dynamicweb emits a sitewide <base href>, so a bare "#overview" href
     * resolves against the FRONT PAGE and navigates away instead of scrolling.
     * Every link in the strip therefore has to carry the current path in front
     * of its fragment. TC_AnchorNav.cshtml already emits them that way; this
     * re-points them after load, which is what keeps them right on a page whose
     * URL the client changed (a facet, a variant, a paging step).
     *
     * IT ALSO FILLS AN EMPTY STRIP. Swift stores a repeater as an item-list id,
     * so a serialized layer can ship the TC_AnchorNav paragraph but not its
     * TC_AnchorNav_Item children - the strip lands on the page with no links in
     * it. When the list is empty this builds it from the section headings the
     * page actually renders: every `main h2[id]`, in document order, using the
     * heading's own text as the label. A skeleton and a hand-maintained jump
     * list drift apart; reading the headings means they cannot.
     *
     * An editor who wants different words or a different order fills the
     * repeater, and the discovered list is not used at all.
     *
     * No marker string is written and no state is stamped on <body>: the strip
     * either has links in it or it does not, and that is the whole proof.
     * -------------------------------------------------------------------- */
    function anchorStrip() {
        var navs = document.querySelectorAll("[data-td-anchornav]");
        if (!navs.length) { return; }

        /* The QUERY is part of the base. A PDP reached as ?GroupID=..&ProductID=..
         * loses its product on every anchor click when the base is the path alone,
         * and lands on the product LIST (Foundry #1280, same shape as #1248). */
        var path = (window.location.pathname || "") + (window.location.search || "");

        Array.prototype.forEach.call(navs, function (nav) {
            var list = nav.querySelector(".td-anchornav__list");
            if (!list) { return; }

            if (!list.querySelector("a")) {
                var main = document.querySelector("main") || document.body;
                var headings = main ? main.querySelectorAll("h2[id]") : [];

                Array.prototype.forEach.call(headings, function (heading) {
                    var label = (heading.textContent || "").trim();
                    if (!heading.id || !label) { return; }
                    /* A heading block #33 of default_custom.css hid with its empty
                     * section renders no box, and a link to it would jump nowhere. */
                    if (!heading.getClientRects().length) { return; }

                    var li = document.createElement("li");
                    li.className = "td-anchornav__item";

                    var a = document.createElement("a");
                    a.className = "td-anchornav__link";
                    a.setAttribute("data-td-anchor", heading.id);
                    a.textContent = label;
                    a.href = path + "#" + heading.id;

                    li.appendChild(a);
                    list.appendChild(li);
                });
            }

            Array.prototype.forEach.call(list.querySelectorAll("[data-td-anchor]"), function (a) {
                a.href = path + "#" + a.getAttribute("data-td-anchor");
                /* An authored link whose section block #33 hid (an empty BOM, no
                 * documents, no relations) is dropped with it. A link whose target
                 * is not on the page at all is left alone: that is an authoring
                 * gap to see, not a state to mask. */
                var target = document.getElementById(a.getAttribute("data-td-anchor"));
                var item = a.closest ? a.closest(".td-anchornav__item, li") : null;
                if (target && item && !target.getClientRects().length) { item.hidden = true; }
            });
        });
    }

    /* ----------------------------------------------------------------------
     * THE PRICE NOTICE. One line above a product list whose prices are hidden
     * from this visitor, instead of a call to action on every row (owner ruling
     * of 2026-11-23, Foundry #1765).
     *
     * The price template (Paragraph/Swift-v2_ProductPrice/PriceWithSignIn.cshtml)
     * renders a plain link in each row's price cell and carries the notice's
     * words, the action's label and the sign-in address in three data
     * attributes. This reads them from the first row and places one
     * <p class="td-price-notice"> in front of the list. Every word comes from
     * the template, so it went through the translation table: nothing is
     * written here that the server did not send.
     *
     * ONE per page: the first list that carries a lock gets it. "Load more"
     * adds its rows as a further .product-list element, and a notice in front of
     * each would be a second and a third notice down the page. A list whose
     * rows carry no lock gets none, and a notice whose list lost its locks (the
     * list re-rendered for a visitor who has signed in) is removed. The
     * observer is there because Swift replaces the list's rows on a facet, a
     * sort and a paging step; it watches for element changes under <main> only
     * and does its work at most once per frame.
     * -------------------------------------------------------------------- */
    function priceNotice() {
        var lists = document.querySelectorAll(".product-list");
        var served = false;
        Array.prototype.forEach.call(lists, function (list) {
            var previous = list.previousElementSibling;
            var placed = previous && previous.classList && previous.classList.contains("td-price-notice") ? previous : null;
            var lock = list.querySelector("[data-td-price-notice]");
            var words = lock ? lock.getAttribute("data-td-price-notice") : "";

            if (!words || served) {
                if (placed) { placed.parentNode.removeChild(placed); }
                return;
            }
            served = true;
            if (placed || !list.parentNode) { return; }

            var note = document.createElement("p");
            note.className = "td-price-notice";

            var text = document.createElement("span");
            text.className = "td-price-notice__text";
            text.textContent = words;
            note.appendChild(text);

            var href = lock.getAttribute("data-td-price-notice-href");
            var label = lock.getAttribute("data-td-price-notice-action");
            if (href && label) {
                var action = document.createElement("a");
                action.className = "td-price-notice__action";
                action.href = href;
                action.textContent = label;
                note.appendChild(action);
            }

            list.parentNode.insertBefore(note, list);
        });
    }

    function watchLists() {
        var main = document.querySelector("main");
        if (!main || !window.MutationObserver || !document.querySelector(".product-list")) { return; }

        var queued = false;
        new MutationObserver(function () {
            if (queued) { return; }
            queued = true;
            window.requestAnimationFrame(function () {
                queued = false;
                priceNotice();
            });
        }).observe(main, { childList: true, subtree: true });
    }

    /* ----------------------------------------------------------------------
     * THE VARIANT PICK. Picking an option on a product page changes the parts
     * of the page that differ and leaves the rest alone.
     *
     * WHAT SWIFT DOES. A completed selection posts the selector's form and puts
     * the answer in place of everything inside #content. Every picture on the
     * page is a new element and paints again, and the related products list,
     * which a script in the answer loads, is emptied and fetched a second time.
     * Where the server needs more than 200 ms, each of the two requests also
     * lays a dark veil with a spinner over the whole screen. The visitor sees
     * the screen flash twice for a price that changed.
     *
     * WHAT THIS DOES. The answer is the same page: rows of columns
     * ([data-swift-gridcolumn], one per paragraph or product component). This
     * keeps, per innermost column, the HTML the server last sent, compares the
     * answer column by column (paired by paragraph id and type) and replaces
     * only a column whose HTML is different, running its scripts the way Swift
     * does. A script that stands between the columns runs again when
     * its text is different (the data layer's "view_item" names the variant).
     * A column the server sent unchanged keeps its elements: its pictures stay
     * painted and a list it loaded stays loaded, so no second request goes
     * out. The veil is block #39's rule in default_custom.css.
     *
     * WHEN IT STEPS ASIDE. It handles the selector's own whole-page update and
     * nothing else (a selector in a dialog names its own target). When the
     * page around the columns is different in the answer, when a column cannot
     * be paired, or when the content was replaced by something else since the
     * last answer, it does nothing and Swift swaps the whole content as before;
     * the answer then becomes the new reference. Stepping aside is always
     * right: it is the stock behaviour.
     *
     * Swift's events are kept: "updated" still reaches the selector (the
     * address bar and the option states follow it), and "swapped" is sent
     * after the change, as Swift sends it.
     * -------------------------------------------------------------------- */
    function variantPick() {
        var content = document.getElementById("content");
        if (!content || !window.CustomEvent || !content.querySelector("form.js-variant-selector")) { return; }

        /* What the page holds, as the server last sent it: the innermost
         * columns on the page and the HTML each came with, the page around
         * them, and the scripts that stand between them with their text. */
        var columns = [];
        var columnHtml = [];
        var around = null;
        var scripts = [];
        var scriptText = [];
        var awaited = null;           /* an answer Swift is swapping in whole: the next reference */

        /* The innermost columns. A product page is one column (the catalogue
         * app) that holds the product's own rows and columns, so the outer
         * ones would be the whole page again. Only in the server's HTML: once a
         * list has loaded into a column, that column holds the list's own
         * columns, which is why the page side is remembered and not searched. */
        function innermost(el) {
            return el.nodeType === 1 && el.hasAttribute("data-swift-gridcolumn") && !el.querySelector("[data-swift-gridcolumn]");
        }

        function columnsOf(root) {
            return Array.prototype.filter.call(root.querySelectorAll("[data-swift-gridcolumn]"), innermost);
        }

        function inside(node, list) {
            return list.some(function (column) { return column.contains(node); });
        }

        /* The scripts that stand between the columns, in the page's order. The
         * product page has one that reports the viewed variant to the data
         * layer, so its text is different in every answer. */
        function scriptsOf(root, list) {
            return Array.prototype.filter.call(root.querySelectorAll("script"), function (script) {
                return !inside(script, list);
            });
        }

        function same(a, b) {
            return a.getAttribute("id") === b.getAttribute("id") &&
                a.getAttribute("data-dw-itemtype") === b.getAttribute("data-dw-itemtype");
        }

        function fresh(from) {
            var script = document.createElement("script");
            script.textContent = from.textContent;
            Array.prototype.forEach.call(from.attributes, function (attribute) {
                script.setAttribute(attribute.name, attribute.value);
            });
            return script;
        }

        /* Everything but the insides of those columns and the text of the
         * scripts, without the white space between elements, built in a
         * document that loads nothing, so a copied picture is not requested. */
        function aroundOf(root, list) {
            var inert = document.implementation.createHTMLDocument("");
            var box = inert.createElement("div");
            (function copy(from, to) {
                for (var node = from.firstChild; node; node = node.nextSibling) {
                    if (node.nodeType === 3 && !node.nodeValue.trim()) { continue; }
                    var twin = inert.importNode(node, false);
                    to.appendChild(twin);
                    if (node.nodeType === 1 && node.nodeName !== "SCRIPT" && list.indexOf(node) < 0) { copy(node, twin); }
                }
            })(root, box);
            return box.innerHTML;
        }

        function parse(html) {
            var template = document.createElement("template");
            template.innerHTML = html;
            return template.content;
        }

        function read(root) {
            var list = columnsOf(root);
            var loose = scriptsOf(root, list);
            return {
                columns: list,
                html: list.map(function (column) { return column.innerHTML; }),
                around: aroundOf(root, list),
                scripts: loose,
                text: loose.map(function (script) { return script.textContent; })
            };
        }

        /* The page side of a reading: the columns and scripts now on the page,
         * with the server's HTML and text for them. */
        function hold(page, served) {
            columns = page.columns;
            scripts = page.scripts;
            columnHtml = served.html;
            scriptText = served.text;
            around = served.around;
        }

        /* A script that arrived as text does not run. Swift makes each one again
         * after its swap; this does the same, for the replaced column only. */
        function runScripts(root) {
            Array.prototype.forEach.call(root.querySelectorAll("script"), function (old) {
                if (old.src) {
                    var linked = document.createElement("script");
                    linked.src = old.src;
                    document.head.appendChild(linked);
                    return;
                }
                old.parentNode.replaceChild(fresh(old), old);
            });
        }

        var first = read(content);
        hold(first, first);

        /* Capture on the document: Swift sends "updated" to the document and
         * then to the element that asked, without bubbling. The second one is
         * the one that says who asked, and cancelling it holds Swift's swap. */
        document.addEventListener("updated.swift.pageupdater", function (event) {
            var asker = event.target;
            if (!asker || asker === document || !asker.matches || !asker.matches("form.js-variant-selector")) { return; }
            if (asker.getAttribute("data-response-target-element") || event.defaultPrevented) { return; }

            var html = event.detail ? event.detail.html : null;
            var live = document.getElementById("content");
            if (typeof html !== "string" || !live) { return; }

            var answer = read(parse(html));
            var paired = answer.columns.length > 0 &&
                answer.columns.length === columns.length &&
                answer.scripts.length === scripts.length &&
                answer.around === around &&
                columns.every(function (column, i) { return live.contains(column) && same(column, answer.columns[i]); }) &&
                scripts.every(function (script) { return live.contains(script); });
            if (!paired) {
                awaited = { html: html, answer: answer };
                return;
            }

            event.preventDefault();
            var veil = document.getElementById("overlay");
            if (veil && veil.parentNode) { veil.parentNode.removeChild(veil); }

            columns.forEach(function (column, i) {
                var next = answer.html[i];
                if (columnHtml[i] === next) { return; }
                column.innerHTML = next;
                columnHtml[i] = next;
                runScripts(column);
            });

            /* A script between the columns runs again when its text is new: the
             * data layer hears of the variant now on the page, once. */
            answer.scripts.forEach(function (script, i) {
                if (scriptText[i] === answer.text[i] || script.src) { return; }
                var again = fresh(script);
                scripts[i].parentNode.replaceChild(again, scripts[i]);
                scripts[i] = again;
                scriptText[i] = answer.text[i];
            });

            var swapped = new CustomEvent("swapped.swift.pageupdater", {
                cancelable: true,
                detail: { formData: event.detail.formData, html: html }
            });
            document.dispatchEvent(swapped);
            asker.dispatchEvent(swapped);
        }, true);

        /* After a swap, Swift's or the one above: an answer Swift swapped in
         * whole becomes the reference, read from the page right after the swap,
         * before a list in it has loaded; and the anchor strip, which the server
         * may have sent without its links, is filled again. */
        document.addEventListener("swapped.swift.pageupdater", function (event) {
            var pending = awaited;
            awaited = null;
            var live = document.getElementById("content");
            if (pending && live && event.detail && event.detail.html === pending.html) {
                var page = read(live);
                if (page.columns.length === pending.answer.columns.length &&
                    page.scripts.length === pending.answer.scripts.length) {
                    hold(page, pending.answer);
                }
            }
            anchorStrip();
        });
    }
    function run() {
        anchorStrip();
        priceNotice();
        watchLists();
        variantPick();
    }

    if (document.readyState === "loading") {
        document.addEventListener("DOMContentLoaded", run);
    } else {
        run();
    }

})();
