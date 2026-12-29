import { h, render } from "preact";
import htm from "htm";

import { state } from "./reader_common.js";
import { useComputed } from "@preact/signals";
import { FileInfo, LeftToolbar, RightToolbar, SearchableTitle } from "./reader_components.js";
import { ReaderPaginator } from "./reader_paginator.js";

const html = htm.bind(h);

export function ReaderHeader() {
    const hideHeader = useComputed(() => {
        return state.hideHeader.value || state.infiniteScroll.value;
    });

    return html`
        <div id="i2" style=${hideHeader.value ? { display: "none" } : {}}>
            <h1 id="archive-title">
                <${SearchableTitle} fallback="..." />
            </h1>

            <${LeftToolbar} />
            <${RightToolbar} />
            <${ReaderPaginator} />
            <${FileInfo} />
        </div>
    `;
}

export function initializeHeader() {
    render(
        html`<${ReaderHeader} />`, document.getElementById("header"));
}
