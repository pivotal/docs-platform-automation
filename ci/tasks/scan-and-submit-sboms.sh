#!/bin/bash
set -euxo pipefail

VERSION="$(cat version/version)"
RELEASE_LINE="$(echo $VERSION | rev | cut -d'.' -f2- | rev)"
GITHUB_COMMIT="$(git -C docs-platform-automation-with-docs rev-parse HEAD)"
GITHUB_REPO_URL="https://github.com/Broadcom/pivotal-docs-platform-automation"

BLACKDUCK_BEARER_TOKEN="$(curl -sf -X POST "${BLACKDUCK_URL}/api/tokens/authenticate" \
  -H "Authorization: token ${BLACKDUCK_API_TOKEN}" \
  -H "Accept: application/vnd.blackducksoftware.user-4+json" \
  | jq -r '.bearerToken')"

BLACKDUCK_PROJECT_HREF="$(curl -sf -G "${BLACKDUCK_URL}/api/projects" \
  --data-urlencode "q=name:${BLACKDUCK_PROJECT_NAME}" \
  -H "Authorization: Bearer ${BLACKDUCK_BEARER_TOKEN}" \
  -H "Accept: application/json" \
  | jq -r --arg name "$BLACKDUCK_PROJECT_NAME" '.items[] | select(.name == $name) | ._meta.href')"

BLACKDUCK_PROJECT_URL="$(curl -sf -G "${BLACKDUCK_PROJECT_HREF}/versions" \
  --data-urlencode "q=versionName:${VERSION}" \
  -H "Authorization: Bearer ${BLACKDUCK_BEARER_TOKEN}" \
  -H "Accept: application/json" \
  | jq -r --arg name "$VERSION" '.items[] | select(.versionName == $name) | ._meta.href')"

if [[ -z "$BLACKDUCK_PROJECT_URL" || "$BLACKDUCK_PROJECT_URL" == "null" ]]; then
  echo "ERROR: Black Duck version '${VERSION}' not found in project '${BLACKDUCK_PROJECT_NAME}'. It is created by the paired blackduck-scan job; run that job for this version first." >&2
  exit 1
fi

echo "BlackDuck URL: $BLACKDUCK_PROJECT_URL"
echo "GitHub repo: $GITHUB_REPO_URL"
echo "GitHub branch: $GITHUB_BRANCH"
echo "GitHub commit: $GITHUB_COMMIT"

# Remove RC suffix from RELEASE_LINE if TAGS is DEV
if [ "$TAGS" = '["DEV"]' ]; then
  RELEASE_LINE="${RELEASE_LINE%-rc*}"
  RELEASE_LINE="$(echo $RELEASE_LINE | rev | cut -d'.' -f2- | rev)"
fi

mkdir -p platform-automation-product
tar -xf packaged-product/artifacts*.tar.gz -C platform-automation-product

mkdir -p platform-automation-image
tar -xf platform-automation-product/platform-automation-image-$VERSION.tgz -C platform-automation-image
syft platform-automation-image -o cyclonedx-json@1.6=platform-automation-image-sbom
pa_image_sha=$(sha1sum platform-automation-product/platform-automation-image-$VERSION.tgz | cut -d' ' -f1)

mkdir -p vsphere-platform-automation-image
tar -xf platform-automation-product/vsphere-platform-automation-image-$VERSION.tar.gz -C vsphere-platform-automation-image
syft vsphere-platform-automation-image -o cyclonedx-json@1.6=platform-automation-vsphere-image-sbom
pa_vsphere_image_sha=$(sha1sum platform-automation-product/vsphere-platform-automation-image-$VERSION.tar.gz | cut -d' ' -f1)

cat << MANIFEST > manifest.yml
---
kind: tvs.tanzu.broadcom.com/build@1.0.0
build:
  component: "platform-automation"
  version: "$VERSION"
  release-line: "$RELEASE_LINE"
  tags: $TAGS
  artifacts:
    - name: "platform-automation-task-image"
      version: "$VERSION"
      digest: $pa_image_sha
      kind: "ARCHIVE"
      detailed-kind: "oci image tarball"
      bom-for-scanner: "platform-automation-image-sbom"
      artifactory-url-waived: true
      blackduck-url: "$BLACKDUCK_PROJECT_URL"
      github-repos:
        - url: "$GITHUB_REPO_URL"
          branch: "$GITHUB_BRANCH"
          commit: "$GITHUB_COMMIT"
    - name: "platform-automation-vsphere-image"
      version: "$VERSION"
      digest: $pa_vsphere_image_sha
      kind: "ARCHIVE"
      detailed-kind: "oci image tarball"
      bom-for-scanner: "platform-automation-vsphere-image-sbom"
      artifactory-url-waived: true
      blackduck-url: "$BLACKDUCK_PROJECT_URL"
      github-repos:
        - url: "$GITHUB_REPO_URL"
          branch: "$GITHUB_BRANCH"
          commit: "$GITHUB_COMMIT"
MANIFEST

chmod +x tvs-cli/tvs-linux-amd64
./tvs-cli/tvs-linux-amd64 submit manifest.yml --verbose 