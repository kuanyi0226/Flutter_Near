const {wikiSearchKeywordHashes} = require("../lib/wiki_search");

const accessToken = process.env.FIREBASE_ACCESS_TOKEN;
const projectId = process.env.GCLOUD_PROJECT ?? process.env.GOOGLE_CLOUD_PROJECT;
const dryRun = process.argv.includes("--dry-run");

if (!accessToken || !projectId) {
  throw new Error("FIREBASE_ACCESS_TOKEN and GCLOUD_PROJECT are required.");
}

const documentsRoot =
  `https://firestore.googleapis.com/v1/projects/${projectId}` +
  "/databases/(default)/documents";

async function firestoreRequest(url, options = {}) {
  const response = await fetch(url, {
    ...options,
    headers: {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
      ...(options.headers ?? {}),
    },
  });
  if (!response.ok) {
    throw new Error(`Firestore REST ${response.status}: ${await response.text()}`);
  }
  return response.status === 204 ? null : response.json();
}

function stringField(fields, name) {
  return typeof fields?.[name]?.stringValue === "string" ?
    fields[name].stringValue : "";
}

function rawComments(fields) {
  const values = fields?.comments?.arrayValue?.values;
  return Array.isArray(values) ? values : [];
}

function commentFields(rawComment) {
  return rawComment?.mapValue?.fields ?? {};
}

function publicUserName(document) {
  const userName = stringField(document?.fields, "userName").trim();
  return userName === "" ? "過客" : userName.slice(0, 40);
}

function documentPath(documentName) {
  return documentName.split("/documents/")[1] ?? "";
}

function encodedDocumentPath(path) {
  return path.split("/").map(encodeURIComponent).join("/");
}

function arraysEqual(left, right) {
  return JSON.stringify(left) === JSON.stringify(right);
}

async function main() {
  const queryResults = await firestoreRequest(`${documentsRoot}:runQuery`, {
    method: "POST",
    body: JSON.stringify({
      structuredQuery: {
        from: [{collectionId: "wiki", allDescendants: true}],
      },
    }),
  });
  const wikiDocuments = queryResults
    .map((result) => result.document)
    .filter((document) => {
      if (!document) return false;
      const segments = documentPath(document.name).split("/");
      return segments.length === 4 &&
        segments[0] === "stations" &&
        segments[2] === "wiki";
    });
  const missingAuthorUids = new Set();

  for (const document of wikiDocuments) {
    for (const rawComment of rawComments(document.fields)) {
      const fields = commentFields(rawComment);
      if (
        stringField(fields, "authorName").trim() === "" &&
        stringField(fields, "authorUid") !== ""
      ) {
        missingAuthorUids.add(stringField(fields, "authorUid"));
      }
    }
  }

  const userNames = new Map();
  for (const uid of missingAuthorUids) {
    try {
      const userDocument = await firestoreRequest(
        `${documentsRoot}/users/${encodeURIComponent(uid)}`,
      );
      userNames.set(uid, publicUserName(userDocument));
    } catch (error) {
      if (!String(error).includes("Firestore REST 404:")) throw error;
      userNames.set(uid, "過客");
    }
  }

  const updates = [];
  for (const document of wikiDocuments) {
    const existingComments = rawComments(document.fields);
    const comments = existingComments.map((rawComment) => {
      const fields = commentFields(rawComment);
      const authorName = stringField(fields, "authorName").trim();
      const authorUid = stringField(fields, "authorUid");
      if (authorName !== "") return rawComment;
      return {
        ...rawComment,
        mapValue: {
          ...(rawComment.mapValue ?? {}),
          fields: {
            ...fields,
            authorName: {stringValue: userNames.get(authorUid) ?? "過客"},
          },
        },
      };
    });
    const searchableComments = comments.map((rawComment) => {
      const fields = commentFields(rawComment);
      return {
        body: stringField(fields, "body"),
        status: stringField(fields, "status"),
      };
    });
    const title = stringField(document.fields, "title");
    const searchKeywordHashes = wikiSearchKeywordHashes(
      title,
      stringField(document.fields, "body"),
      searchableComments,
    );
    const existingKeywordHashes = (
      document.fields?.searchKeywordHashes?.arrayValue?.values ?? []
    ).map((value) => value.stringValue ?? "");
    const hasDeletedField =
      typeof document.fields?.deleted?.booleanValue === "boolean";
    const deleted = document.fields?.deleted?.booleanValue === true;
    if (
      !arraysEqual(comments, existingComments) ||
      document.fields?.searchKeywords !== undefined ||
      !hasDeletedField ||
      !arraysEqual(searchKeywordHashes, existingKeywordHashes)
    ) {
      updates.push({
        document,
        comments,
        deleted,
        searchKeywordHashes,
      });
    }
  }

  console.log(JSON.stringify({
    dryRun,
    wikiReads: wikiDocuments.length,
    userReads: missingAuthorUids.size,
    wikiWrites: updates.length,
  }));
  if (dryRun) return;

  for (const update of updates) {
    const path = encodedDocumentPath(documentPath(update.document.name));
    await firestoreRequest(
      `${documentsRoot}/${path}` +
      "?updateMask.fieldPaths=comments" +
      "&updateMask.fieldPaths=deleted" +
      "&updateMask.fieldPaths=searchKeywords" +
      "&updateMask.fieldPaths=searchKeywordHashes",
      {
        method: "PATCH",
        body: JSON.stringify({
          fields: {
            comments: {arrayValue: {values: update.comments}},
            deleted: {booleanValue: update.deleted},
            searchKeywordHashes: {
              arrayValue: {
                values: update.searchKeywordHashes.map((value) => ({
                  stringValue: value,
                })),
              },
            },
          },
        }),
      },
    );
  }
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
