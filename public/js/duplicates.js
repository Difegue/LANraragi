/**
 * Duplicate Operations
 */
import * as LRR from "./mod/common.js";
import * as Server from "./mod/server.js";
import I18N from "i18n";

const Duplicates = {};


Duplicates.initializeAll = function () {
    // bind events to DOM
    $(document).on("click.goback", "#goback", () => { window.location.replace("./"); });
    $(document).on("mouseenter.thumbnail-wrapper", ".thumbnail-wrapper", (e) => $(e.currentTarget).find(".thumbnail-popover").show());
    $(document).on("mouseleave.thumbnail-wrapper", ".thumbnail-wrapper", (e) => $(e.currentTarget).find(".thumbnail-popover").hide());

    $(document).on("click.find-duplicates", ".find-duplicates", Duplicates.findDuplicates);
    $(document).on("click.clear-duplicates", ".clear-duplicates", () => { window.location.href = new LRR.ApiURL("/duplicates?delete=1"); });
    $(document).on("click.delete-archive", ".delete-archive", Duplicates.deleteArchive);
    $(document).on("click.delete-selected", ".delete-selected", Duplicates.deleteArchives);

    let dupeMinionJob = localStorage.getItem("dupeMinionJob");
    if (dupeMinionJob !== null) {
        // If we are searching for duplicates, show the processing message
        $(".find-duplicates").hide();
        $("#processing").show();

        Duplicates.pollMinionJob(dupeMinionJob);
    }

    if (localStorage.getItem("previousDupeJob") !== null) {
        // Remove the previous job from localStorage
        localStorage.removeItem("previousDupeJob");
        // We had a previous job, show the "no duplicates" message if there's no dupe data on the page
        $("#nodupes").show();
    }

    $(document).on("change.duplicate-select-condition", ".duplicate-select-condition", Duplicates.conditionChange);
};

/**
 * Sends a POST request to queue a find_duplicates job,
 * detecting archive duplicates based on their thumbnail hashes.
 */
Duplicates.findDuplicates = function () {

    $(".find-duplicates").hide();
    $("#processing").show();

    Server.callAPI("/api/minion/find_duplicates/queue?args=[5]&priority=0", "POST",
        "Queued up a job to find duplicates! Stay tuned for updates or check the Minion console.",
        I18N.MinionSendError,
        (data) => {
            // Disable the buttons to avoid accidental double-clicks.
            $(".find-duplicates").prop("disabled", true);
            localStorage.dupeMinionJob = data.job;

            Duplicates.pollMinionJob(data.job);
        },
    );
};

Duplicates.pollMinionJob = function (job) {
    // Check minion job state periodically while we're on this page
    Server.checkJobStatus(
        job,
        true,
        () => {
            // Refresh the window so that the newly found duplicates are shown.
            // Make sure the URL doesn't contain delete=1 so we don't instantly delete them.
            if (window.location.href.includes("delete=1")) {
                window.location.href = window.location.href.replace(/delete=1/, "");
            }
            else {
                // If the job is done, reload the page to show the results.
                let job = localStorage.getItem("dupeMinionJob");
                localStorage.setItem("previousDupeJob", job);
                localStorage.removeItem("dupeMinionJob");
                window.location.reload();
            }
        },
        (error) => {
            $(".find-duplicates").prop("disabled", false);
            LRR.showErrorToast(I18N.MinionCheckError, error);
        },
    );
};

/**
 * Takes a group of rows that should be removed from the page.
 * First removes the rows themselves.
 * Then checks if the group is empty or has 1 item to delete it as well.
 * Afterwards, clears and re-applies the row highlighting to have alternating row colors.
 * @param {*} rows The archives' rows
 */
Duplicates.removeRows = function (rows) {
    const groups = rows.closest(".duplicate-group");
    rows.remove();
    groups.filter((_, group) => $(group).find("tr[data-id]").length < 2).remove();
    // The template stripes rows by their position: stripe the rows left again
    groups.each((_, group) => $(group).find("tr.gtr0, tr.gtr1").each((i, row) => $(row).removeClass("gtr0 gtr1").addClass(`gtr${i % 2}`)));
};

Duplicates.compareDuplicates = function (rows, field, fieldType, order = "desc") {
    var values = [];
    var rowToExclude = null;

    // Determine comparator and starting value based on order
    var comparator = order === "asc" ? Math.min : Math.max;
    var targetValue = order === "asc" ? Infinity : -Infinity;

    // Function to parse the value based on the field type
    function parseValue(value) {
        if (fieldType === "integer") {
            return parseInt(value, 10);
        } else if (fieldType === "float") {
            return parseFloat(value);
        } else if (fieldType === "date") {
            return new Date(value).getTime();
        }
        return value;
    }
    // Iterate over rows to find the target row based on the comparator
    rows.each(function () {
        var row = $(this);
        var value = parseValue(row.find(`.${field}`).text());
        values.push(value);

        if (comparator(value, targetValue) === value) {
            targetValue = value;
            rowToExclude = row;
        }
    });

    // Do not check anything if all values are equal
    var allEqual = values.every((val) => val === values[0]);
    if (allEqual) return;

    // Iterate over rows again to check the checkbox for all rows except the target row
    rows.each(function () {
        var row = $(this);
        if (rowToExclude && row[0] !== rowToExclude[0]) {
            row.find(".form-check-input").prop("checked", true);
        }
    });
};

Duplicates.conditionChange = function (event) {
    var option = $(event.target).val();

    // Clear current selection
    $(".form-check-input").prop("checked", false);

    // Early return if none should be selected
    if (option === "none") {
        return;
    }

    $(".duplicate-group").each((_, group) => {
        const rowsInGroup = $(group).find("tr[data-id]");

        // Compare rows in group according to selected option
        switch (option) {
            case "less-tags":
                Duplicates.compareDuplicates(rowsInGroup, "tag-count", "integer");
                break;
            case "less-size":
                Duplicates.compareDuplicates(rowsInGroup, "file-size", "float");
                break;
            case "less-pages":
                Duplicates.compareDuplicates(rowsInGroup, "page-count", "integer");
                break;
            case "not-old":
                Duplicates.compareDuplicates(rowsInGroup, "date-added", "date");
                break;
            case "not-young":
                Duplicates.compareDuplicates(rowsInGroup, "date-added", "date", "asc");
                break;
        };
    });
};

Duplicates.deleteArchive = function (event) {
    const row = $(event.currentTarget).closest("tr");
    LRR.showPopUp({
        text: I18N.ConfirmArchiveDeletion,
        icon: "warning",
        showCancelButton: true,
        focusConfirm: false,
        confirmButtonText: I18N.ConfirmYes,
        reverseButtons: true,
        confirmButtonColor: "#d33",
    }).then((result) => {
        if (result.isConfirmed) {
            Server.deleteArchive(row.attr("data-id"), () => Duplicates.removeRows(row));
        }
    });
};

Duplicates.deleteArchives = function () {
    LRR.showPopUp({
        text: I18N.ConfirmArchivesDeletion,
        icon: "warning",
        showCancelButton: true,
        focusConfirm: false,
        confirmButtonText: I18N.ConfirmYes,
        reverseButtons: true,
        confirmButtonColor: "#d33",
    }).then((result) => {
        if (result.isConfirmed) {
            $(".duplicate-group tr[data-id]").has(".form-check-input:checked").each((_, row) => {
                Server.deleteArchive(row.dataset.id, () => Duplicates.removeRows($(row)));
            });
        }
    });
};

jQuery(() => {
    Duplicates.initializeAll();
});
