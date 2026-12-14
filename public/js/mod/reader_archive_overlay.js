/**
 * Reader archive overlay.
 */
import * as Server from "./server.js";
import * as LRR from "./common.js";
import I18N from "i18n";
import { state, goToPage, loadContentData, stopAutoNextPage, toggleOverlay, closeOverlays, getArchiveForPage } from "./reader_common.js";
import { Rating, SearchableTitle, ToggleLink } from "./reader_components.js";
import htm from "htm";
import { h, render } from "preact";
import { ApiURL, Tags } from "./common.js";
import { useEffect, useRef, useState } from "preact/hooks";
import { batch, useComputed } from "@preact/signals";
import { Show } from "@preact/signals/utils";

const html = htm.bind(h);

const NESTED_INDENT = "\u00a0\u00a0\u00a0";

/**
 * @param {string} id Archive or tankoubon id
 * @param {boolean} isTank Whether that id addresses a tankoubon
 * @returns {string} API path, without query string
 */
function thumbnailEndpoint(id, isTank) {
    return isTank ? `/api/tankoubons/${id}/thumbnail` : `/api/archives/${id}/thumbnail`;
}

function PageThumbnail({ src, alt, ready }) {
    const [loadedSrc, setLoadedSrc] = useState(null);
    const [failedSrc, setFailedSrc] = useState(null);

    const srcUrl = src.toString();
    const loaded = loadedSrc === srcUrl;
    const failed = failedSrc === srcUrl;
    const settled = (ready && loaded) || failed;

    return html`
        ${!settled && html`<i class="fas fa-circle-notch fa-spin thumb-spinner" aria-hidden="true"></i>`}
        <img
            src=${failed ? new ApiURL("/img/noThumb.png") : src}
            alt=${alt}
            loading="lazy"
            style=${loaded ? "" : "visibility: hidden"}
            onLoad=${() => setLoadedSrc(srcUrl)}
            onError=${() => failed ? setLoadedSrc(srcUrl) : setFailedSrc(srcUrl)}
        />
    `;
}

function PageList() {
    let firstPage = useComputed(() => {
        return state.currentChapter.value ? state.currentChapter.value.startPage : 1;
    });

    let lastPage = useComputed(() => {
        return state.currentChapter.value ? state.currentChapter.value.endPage : state.pages.value.length;
    });

    function setThumbnail(e, pageNumber) {
        e.preventDefault();
        // Stop event propagation to avoid going to page
        e.stopPropagation();

        return Server.callAPI(`${thumbnailEndpoint(state.id, state.isTank)}?page=${pageNumber}`,
            "PUT", I18N.ReaderUpdateThumbnail(pageNumber), I18N.ReaderUpdateThumbnailError, null);
    }

    /**
     * @param {MouseEvent} e
     * @param {number} pageNumber 1-based page number printed on the card
     */
    function onImgClick(e, pageNumber) {
        if (pageNumber < 1) {
            console.error(`Invalid page number, should be a positive integer: ${pageNumber}`);
        }
        e.preventDefault();
        closeOverlays();
        return goToPage(pageNumber - 1);
    }

    const isLoaded = useComputed(() => {
        return state.pages.value.length > 0;
    });

    const pages = useComputed(/** @return {Array<number>} */ () => {
        const range = state.pages.value.slice(firstPage.value - 1, lastPage.value)
            .map((_, index) => firstPage.value + index);

        if (!state.overlayFiltered.value) {
            return range;
        }

        return range.filter((pageNumber) => state.stampedPages.value.includes(getArchiveForPage(pageNumber).localPage));
    });

    const thumbCss = localStorage.cropthumbs === "true" ? "id3" : "id3 nocrop";

    return html`
        ${!isLoaded.value && html`
            <div id="extract-spinner" style="width: 80%; margin-left: auto; margin-right: auto">
                <p class="loading-spinner">
                    <i id="spinner" class="fa fa-dharmachakra fa-4x fa-spin"></i>
                </p>
                ${I18N.WorkingOnIt}
            </div>
        `}

        ${isLoaded.value && html`
            <div class="page-list">
                ${pages.value.map((pageNumber) => {
                    const { arcId, localPage } = getArchiveForPage(pageNumber);
                    const thumbnailReady = state.pageThumbnails.value.has(pageNumber - 1);
                    const thumbnailUrl = new LRR.ApiURL(`/api/archives/${arcId}/thumbnail?page=${localPage}${thumbnailReady ? "&no_fallback=false" : ""}`);
                    const thumbnailKey = `${arcId}:${localPage}`;

                    return html`
                    <div key=${pageNumber} class="${thumbCss} quick-thumbnail" style='display: inline-block; cursor: pointer'  onclick=${(e) => onImgClick(e, pageNumber)}>
                        <span class='page-number'>${I18N.ReaderPage(pageNumber)}</span>
                        <${PageThumbnail} key=${thumbnailKey} src=${thumbnailUrl} alt=${I18N.ReaderPage(pageNumber)} ready=${thumbnailReady} />
                        <${Show} when="${LRR.isUserLogged}">
                            <a href="#" style="padding:12px; top:2%; left:72%;" 
                               title="${I18N.ReaderSetPageAsThumbnail}"
                               onclick=${(e) => setThumbnail(e, pageNumber)}
                               class="fas fa-file-image page-number set-thumbnail"></a>
                            <a href="#" style="padding:12px; top:80%; left:72%;"
                               title="${I18N.ReaderAddToc}"
                               onclick=${(e) => {e.preventDefault(); e.stopPropagation(); addTocSection(pageNumber); }}
                               class="fas fa-book-medical page-number add-toc"></a>
                        </${Show}>
                    </div>`;
                })}
            </div>
        `}
    `;
}

function ChapterSelector() {
    function isSelectedChapter(chapter) {
        return state.currentChapter.value !== null && chapter.startPage === state.currentChapter.value.startPage;
    }

    function gotoChapter(e) {
        e.preventDefault();
        batch(() => {
            state.overlayFiltered.value = false;
            goToPage(e.target.value - 1);
        });
    }

    /**
     * @param {Array} chapters Chapters to render, along with their children
     * @param {string} indent Text prefix marking a nested chapter
     * @returns {Array} Preact <option> nodes, in the order they should be selectable
     */
    function chapterOptions(chapters, indent = "") {
        return chapters.flatMap((chapter) => {
            const options = [html`
                <option
                        value=${chapter.startPage}
                        selected=${isSelectedChapter(chapter)}>${indent}${chapter.name}</option>
            `];

            if (chapter.chapters && chapter.chapters.length > 0) {
                options.push(...chapterOptions(chapter.chapters, NESTED_INDENT));
            }

            return options;
        });
    }

    function editChapter(e) {
        e.preventDefault();
        addTocSection(state.currentChapter.value.startPage, state.currentChapter.value.name);
    }

    function removeChapter(e) {
        e.preventDefault();
        removeTocSection();
    }

    const showEditControls = useComputed(() => {
        return LRR.isUserLogged() && state.currentChapter.value.chapters === null;
    });


    const shouldBeVisible = useComputed(() => {
        return state.currentChapter.value !== null;
    });

    return html`
        <div class="chapter-selector">
            <${Show} when="${shouldBeVisible}">
                <select class="favtag-btn" id="chapter-select" onchange=${e => gotoChapter(e)}>
                    ${chapterOptions(state.content.value.chapters)}
                </select>
                <${Show} when="${showEditControls}">
                    <a class="fas fa-pencil-alt edit-toc" href="#" style="padding:8px; font-size:14px" title=${I18N.ReaderEditToc} onclick=${e => editChapter(e)}></a>
                    <a class="fas fa-trash-alt remove-toc" href="#" style="padding:8px; font-size:14px" title=${I18N.ReaderDeleteToc} onclick=${e => removeChapter(e)}></a>
                </${Show}>
            </${Show}>
        </div>
    `;
}

export function ArchiveOverlay() {
    const [selectedCategory, setSelectedCategory] = useState("");
    const categoryRef = useRef(null);
    const currentChapter = state.currentChapter.value;
    const previousChapter = useRef(currentChapter);

    useEffect(() => {
        const previous = previousChapter.current;
        if (previous?.startPage !== currentChapter?.startPage || previous?.endPage !== currentChapter?.endPage) {
            state.overlayFiltered.value = false;
        }
        previousChapter.current = currentChapter;
    }, [currentChapter]);

    const editLabel = state.isTank?I18N.EditTankoubon:I18N.EditArchiveMetadata;
    const deleteLabel = state.isTank?I18N.DeleteTankoubon:I18N.DeleteArchive;

    function editArchive(e) {
        e.preventDefault();
        LRR.openInNewTab(new LRR.ApiURL(`/edit?id=${state.id}`));
    }

    async function deleteArchive(e) {
        e.preventDefault();
        closeOverlays();
        try {
            const result = await LRR.showPopUp({
                text: state.isTank ? I18N.ConfirmTankoubonDeletion : I18N.ConfirmArchiveDeletion,
                icon: "warning",
                showCancelButton: true,
                focusConfirm: false,
                confirmButtonText: I18N.ConfirmYes,
                reverseButtons: true,
                confirmButtonColor: "#d33",
            });

            if (result.isConfirmed) {
                if (state.isTank) await Server.deleteTankoubon(state.id, () => { document.location.href = "./"; });
                else await Server.deleteArchive(state.id, () => { document.location.href = "./"; });
            }
        } catch (error) {
            LRR.showErrorToast("error", error);
        }
    }

    function addCategory(e) {
        e.preventDefault();
        if(selectedCategory === "") {
            return;
        }

        const category = state.getCategory(selectedCategory);
        Server.addArchiveToCategory(state.id, selectedCategory)
            .then(() => {
                state.addArchiveCategory(category);

                if (selectedCategory === localStorage.bookmarkCategoryId) {
                    // Turn ON bookmark icon.
                    state.isBookmarked.value = true;
                }
            });
    }

    function removeCategory(e, catId) {
        e.preventDefault();
        Server.removeArchiveFromCategory(state.id, catId).then(() => {
            state.removeArchiveCategory(catId);

            if (catId === localStorage.bookmarkCategoryId) {
                // Turn OFF the bookmark icon
                state.isBookmarked.value = false;
            }
        });
    }

    const overlayBarTitle = useComputed(() => {
        return state.currentChapter.value ? state.currentChapter.value.name : I18N.ReaderPages;
    });

    function onRatyClick(score) {

        let tags = LRR.splitTagsByNamespace(state.content.value.tags);
        let selectedRating = score;

        if (selectedRating === null)
            delete tags.rating;
        else {
            // Create a tag with star emoji corresponding to the rating (e.g. rating:⭐⭐⭐ for a 3-star rating)
            selectedRating = "⭐".repeat(score);
            tags.rating = [selectedRating];
        }

        let tagList = LRR.buildTagList(tags);
        if (state.id.startsWith("TANK_"))
            Server.updateTagsFromTankoubon(state.id, tagList);
        else
            Server.updateTagsFromArchive(state.id, tagList);

        state.content.value = {
            ...state.content.value,
            tags: tagList.join(","),
        };
    }

    const currentRating = useComputed(() => {
        return LRR.splitTagsByNamespace(state.content.value.tags).rating?.at(0).length;
    });

    return html`
        <h2 class="ih" id="archive-title-overlay" style="text-align:center"><${SearchableTitle} fallback=${I18N.ArchiveOverview} /></h2>
        <div id="tagContainer" class="caption caption-tags caption-reader">
            <br />
            <div style="margin-bottom:16px;">
                <div class="id3 nocrop reader-thumbnail">
                    <img id="reader-overview-thumbnail" src=${new ApiURL(thumbnailEndpoint(state.id, state.isTank))} />
                </div>

                <${Show} when="${LRR.isUserLogged}">
                    <div style="display:inline-block; vertical-align: middle;">

                        <h2>${I18N.AdminOptions}</h2>

                        <input id="edit-archive" class='stdbtn' type='button' value=${editLabel} onclick=${editArchive} />
                        <input id="delete-archive" class='stdbtn' type='button' value=${deleteLabel} onclick=${deleteArchive} /><br />

                        <h2>${I18N.Categories}</h2>

                        <div id="archive-categories" style="display:inline-block">
                            ${state.archiveCategories.value.map((category) => html`
                                <div class="gt" style="font-size:14px; padding:4px">
                                    <a href=${new ApiURL(`/?c=${category.id}`)}>
                                        <span class="label">${category.name}</span>
                                    </a>
                                    <a href="#" class="remove-category" onclick=${(e) => removeCategory(e, category.id)} style="margin-left:4px; margin-right:2px">×</a>
                                </div>
                            `)}
                        </div>

                        <br />
                        <span>${I18N.AddTo}</span>
                        <select ref=${categoryRef} id="category" class="favtag-btn" style="width:200px" onchange=${e => setSelectedCategory(e.target.value)}>
                            <option selected value="">${I18N.SelectNoCategory}</option>
                            ${state.categories.value.map((category) => html`
                                <option value=${category.id}>${category.name}</option>
                            `)}
                        </select>
                        <a class="fas fa-plus" id="add-category" href="#" style="padding:12px" onclick=${addCategory} title=${I18N.AddArchiveToCategory}></a>

                        ${!state.isTank && html`
                            <h2>${I18N.Rating}</h2>
                            <${Rating} onClick=${onRatyClick} rating=${currentRating.value} />
                        `}
                    </div>
                </${Show}>
            </div>

            <div class="archive-summary">
                ${state.content.value.summary}
            </div>

            <${Tags} tags=${state.content.value.tags} />
        </div>

        <br /><br />

        <div class="overlay-bar">
            <div class="overlay-bar-left">
                <${ToggleLink} className="fas fa-stamp" id="filter-stamped" title=${I18N.FilterStampedPages} active=${state.overlayFiltered.value} onClick=${(e) => {e.preventDefault(); state.overlayFiltered.value = !state.overlayFiltered.value; }} />
            </div>
            <h2 id="overlay-section" class="ih">${overlayBarTitle.value}</h2>
            <${ChapterSelector} />
        </div>

        ${state.archiveOverlayOpen.value && html`<${PageList} />`}
    `;
}

export function initializeArchiveOverlay() {
    render(
        html`<${ArchiveOverlay} />`, document.getElementById("archivePagesOverlay"));
}

/**
 * @param {number} pageNumber 1-based global page number the new section starts at
 * @param {?string} currentTitle name of the existing section, when editing one
 */
export async function addTocSection(pageNumber, currentTitle = null) {
    if (pageNumber < 1) {
        console.error(`Invalid page number, should be a positive integer: ${pageNumber}`);
    }

    closeOverlays();
    const result = await LRR.showPopUp({
        title: I18N.ReaderTocPrompt,
        input: "text",
        inputPlaceholder: currentTitle || I18N.UntitledChapter,
        inputAttributes: {
            autocapitalize: "off",
        },
        showCancelButton: true,
        reverseButtons: true,
    });
    if (result.isConfirmed && result.value.trim() !== "") {
        const { arcId, localPage } = getArchiveForPage(pageNumber);
        const params = new URLSearchParams({ page: localPage, title: result.value });
        await Server.callAPI(`/api/archives/${arcId}/toc?${params.toString()}`, "PUT", "Chapter added!", I18N.ReaderTocError,
            () => loadContentData().then(() => {
                toggleArchiveOverlay();
                return goToPage(pageNumber - 1);
            })
        );
    } else {
        toggleArchiveOverlay();
    }
}

export async function removeTocSection() {

    closeOverlays();
    const result = await LRR.showPopUp({
        text: I18N.ReaderDeleteTocPrompt,
        icon: "warning",
        showCancelButton: true,
        focusConfirm: false,
        confirmButtonText: I18N.ConfirmYes,
        reverseButtons: true,
        confirmButtonColor: "#d33",
    });
    if (result.isConfirmed) {
        const { arcId, localPage } = getArchiveForPage(state.currentChapter.value.startPage);
        return Server.callAPI(`/api/archives/${arcId}/toc?page=${localPage}`, "DELETE", "Chapter removed!", I18N.ReaderTocError,
            () => loadContentData().then(() => {
                toggleArchiveOverlay();
            })
        );
    } else {
        toggleArchiveOverlay();
    }
}

export function toggleArchiveOverlay() {
    stopAutoNextPage();
    state.archiveOverlayOpen.value = !state.archiveOverlayOpen.value;
    return toggleOverlay("#archivePagesOverlay");
}
