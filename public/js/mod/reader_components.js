import { h } from "preact";
import htm from "htm";
import fscreen from "fscreen";
import { useComputed } from "@preact/signals";
import { Show } from "@preact/signals/utils";

import { state, toggleBookmark, toggleHelp, toggleMangaMode, toggleAutoNextPage, toggleFullScreen } from "./reader_common.js";
import { toggleSettingsOverlay } from "./reader_options.js";
import { toggleArchiveOverlay } from "./reader_archive_overlay.js";

import I18N from "i18n";
import { ApiURL, isUserLogged } from "./common.js";
import { useEffect, useRef } from "preact/hooks";

const html = htm.bind(h);

export function ToggleButton({ id, active, onClick, label }) {
    return html`<input id=${id} class="favtag-btn config-btn ${active ? "toggled" : ""}"
        type="button" onClick=${onClick} value=${label} />`;
}

export function ToggleLink({ id, active, onClick, title, className }) {
    return html`<a
        class="${className} ${active ? "toggled" : ""}"
        id=${id}
        href="#"
        style="padding:8px; font-size:14px"
        onClick=${onClick}
        title=${title}
    ></a>`;
}

export function BookmarkButton() {
    const style = useComputed(() => {
        if (!isUserLogged()) {
            return "opacity: 0.5; cursor: not-allowed;";
        }
        return "";
    });

    return html`
        <${Show} when=${state.bookmarkLinkConfigured}>
            <a class="${state.isBookmarked.value ? "fa" : "far"} fa-bookmark fa-2x" style="${style}" href="#" title=${I18N.ToggleBookmark} onclick=${(e) => {e.preventDefault();toggleBookmark();}}></a>
        </${Show}>
    `;
}

export function FileInfo() {
    const title = useComputed(() => {
        if (state.showingSinglePage.value) {
            return `${state.filename.value} :: ${state.width.value} x ${state.height.value} :: ${state.size.value} KB`;
        } else {
            return `${state.filename.value} - ${state.filenameDoublePage.value} :: ${state.width.value + state.width2.value} x ${state.height.value} :: ${state.size.value + state.size2.value} KB`;
        }
    });

    return html`
        <div class="file-info" title=${title.value}>${title.value}</div>
    `;
}

export function LeftToolbar() {
    return html`
        <div class="absolute-options absolute-left">
            <a class="fa fa-cog fa-2x" href="#" title=${I18N.ReaderSettings} onClick=${(e) => { e.preventDefault(); toggleSettingsOverlay(); }}></a>
            <a class="fa fa-question-circle fa-2x" href="#" title=${I18N.Help} onClick=${(e) => { e.preventDefault(); toggleHelp(); }}></a>
            <${BookmarkButton} />
        </div>
    `;
}
export function RightToolbar() {
    return html`
        <div class="absolute-options absolute-right">
            <a class="fa fa-${state.mangaMode.value ? "arrow-left" : "arrow-right"} fa-2x reading-direction" href="#" title=${I18N.ReadingDirection} onClick=${(e) => { e.preventDefault(); toggleMangaMode(); }}></a>
            <a class="fa ${!state.autoNextPage.value?"fa-stopwatch":""} fa-2x toggle-auto-next-page" href="#" title=${I18N.AutoNextPage} onClick=${(e) => { e.preventDefault(); toggleAutoNextPage(); }}>
                ${state.autoNextPage.value ? state.autoNextPageCountdown.value : ""}
            </a>
            <a class="fa fa-th fa-2x" href="#" title=${I18N.ArchiveOverview} onClick=${(e) => { e.preventDefault(); toggleArchiveOverlay(); }}></a>
            <a class="fa fa-compress fa-2x" href="#" title=${I18N.FullScreen} onClick=${(e) => { e.preventDefault(); toggleFullScreen(); }} style=${!fscreen.fullscreenEnabled ? { display: "none" } : {}}></a>
        </div>
    `;
}

/**
 * Preact-wrapper for raty.js. Only used in archive overlay, so reusability is not confirmed.
 */
export function Rating({rating, onClick}) {
    const ratyEl = useRef(null);
    const ratyInstance = useRef(null);

    useEffect(() => {
        const raty = new Raty(ratyEl.current, {
            starType: `i`,
            cancelButton: true,
            cancelClass: `fas fa-trash raty-cancel`,
            cancelHint: I18N.ReaderClearRating,
            cancelPlace: `right`,
            score: rating,
            click: onClick});
        raty.init();
        ratyInstance.current = raty;

        return () => {
            ratyInstance.current = null;
            ratyEl.current?.replaceChildren();
        };
    }, []);

    useEffect(() => {
        ratyInstance.current?.score(rating);
    }, [rating]);

    return html`<div ref=${ratyEl}></div>`;
}

export function SearchableTitle({fallback}) {
    const hasTitle = useComputed(() => {
        return state.content.value.title !== "";
    });

    const artistName = useComputed(() => {
        const artist = state.content.value.tags.match(/artist:([^,]+)(?:,|$)/i);
        if (artist) {
            return artist[1];
        }
        return "";
    });

    const artistSearchUrl = useComputed(() => {
        return new ApiURL(`/?sort=0&q=artist%3A${encodeURIComponent(artistName.value)}%24&`);
    });

    return html`
        <${Show} when=${hasTitle} fallback=${fallback}>
            ${artistName.value !== "" ?
                    html`<span>${state.content.value.title} by <a href="${artistSearchUrl}">${artistName}</a></span>` :
                    html`<span>${state.content.value.title}</span>`
            }
        <//>
    `;
}