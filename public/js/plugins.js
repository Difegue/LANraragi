/**
 * Plugin Operations
 */
import * as Server from "./mod/server.js";
import * as LRR from "./mod/common.js";
import I18N from "i18n";

const Plugins = {};
Plugins.saveQueue = Promise.resolve();

Plugins.initializeAll = function () {
    // bind events to DOM
    $(document).on("click.return", "#return", () => { window.location.href = new LRR.ApiURL("/"); });
    //$(document).on("click.pluginRegistries", "#plugin-registries", () => { window.location.href = new LRR.ApiURL("/config/plugins/registry"); });
    $(document).on("click.pluginSettings", ".plugin-settings-btn", Plugins.openSettings);
    $(document).on("click.pluginTab", ".plugin-tab", Plugins.switchTab);
    $(document).on("click.toggleArchiveTitle", "#replacetitles", Plugins.queueSave);

    // Open collapsibles by default
    $(".collapsible-title").trigger("click", [false]);
    Plugins.initSortable();

    $(document).on("click.triggerScript", ".trigger-script-btn", function () {
        const namespace = $(this).data("namespace");
        if (namespace) {
            Server.triggerScript(namespace);
        }
    });

    // Handler for file uploading.
    $("#fileupload").fileupload({
        url: "/config/plugins/upload",
        dataType: "json",
        done(e, data) {
            if (data.result.success) {
                LRR.toast({
                    heading: I18N.PluginUploadSuccess,
                    text: I18N.PluginUploadDesc(data.result.name),
                    icon: "info",
                    hideAfter: 10000,
                });
            } else {
                LRR.toast({
                    heading: I18N.PluginUploadError,
                    text: data.result.error,
                    icon: "error",
                    hideAfter: false,
                });
            }
        },

    });
};

Plugins.initSortable = function () {
    const automaticList = document.getElementById("metadata-auto-list");
    const manualList = document.getElementById("metadata-manual-list");
    if (!automaticList || !manualList || typeof Sortable === "undefined") return;

    const options = {
        group: "metadata-plugin-lists",
        animation: 150,
        ghostClass: "sortable-ghost",
        chosenClass: "sortable-chosen",
        filter: "button, input, a",
        onEnd: Plugins.metadataOrderChanged,
    };

    Sortable.create(automaticList, {
        ...options,
        handle: ".drag-handle",
    });

    Sortable.create(manualList, options);
};

Plugins.metadataOrderChanged = function (event) {
    // If the plugin was dragged into the autolist, it's now enabled
    const automatic = event.to.id === "metadata-auto-list";
    const $row = $(event.item);

    // Toggle the enabled/order input 
    $row.find(".plugin-order-input").prop("disabled", !automatic);

    // Only save if the plugin was moved between lists or if it was reordered in the auto list
    if (event.from.id !== event.to.id || automatic)
        Plugins.queueSave();
};

Plugins.queueSave = function () {
    Plugins.saveQueue = Plugins.saveQueue.then(() => Server.saveFormData("#editPluginForm"));
    return Plugins.saveQueue;
};

Plugins.switchTab = function () {
    const $tab = $(this);
    $(".plugin-tab").attr("aria-selected", "false").removeClass("toggled");
    $(".plugin-tab-panel").prop("hidden", true);

    $tab.attr("aria-selected", "true").addClass("toggled");
    $(`#${$tab.attr("aria-controls")}`).prop("hidden", false);
};

Plugins.openSettings = async function () {
    const $button = $(this);
    const $placeholder = $button.siblings(".plugin-settings-placeholder");
    const $settings = $placeholder.children(".plugin-settings-content");
    if (!$settings.length) return;

    $settings.show();
    await LRR.showPopUp({
        title: $button.data("popup-title"),
        html: $settings[0],
        confirmButtonText: I18N.Done,
        width: "40em",
        willClose: () => {
            $settings.hide();
            $placeholder.append($settings);
            Plugins.queueSave();
        },
    });
};

jQuery(() => {
    Plugins.initializeAll();
});
