package main

import (
	"os"
	"path"
	"path/filepath"
	"regexp"
	"testing"

	"github.com/stretchr/testify/require"
)

func TestReadUnmarshalFile(t *testing.T) {
	var sites sites
	err := readUnmarshalFile(linksFile, &sites)
	require.NoError(t, err)
	require.NotNil(t, sites)
	t.Logf("%v sites found: %+v", len(sites), sites)
}

func TestParseJSON(t *testing.T) {
	var common translations
	filePath := path.Join(translationsDir, "common.json")
	err := readUnmarshalFile(filePath, &common)
	require.NoError(t, err)
	require.NotNil(t, common)
	t.Logf("file parsed: %+v", common)
}

func TestLoadInfo(t *testing.T) {
	filePath := path.Join(translationsDir, "en.json")
	info, err := loadInfo(filePath)
	require.NoError(t, err)
	require.NotNil(t, info)
	t.Logf("info.Translations: %+v\n", info.Translations)
	t.Logf("info.Common: %+v\n", info.Common)
	t.Logf("info.Releases: %+v\n", info.Releases)
	t.Logf("info.Sites: %+v\n", info.Sites)
}

func TestDownloadsPagesTargets(t *testing.T) {
	gitlabExe := "https://gitlab.com/getlantern/lantern/-/releases/permalink/latest/downloads/lantern-installer.exe"
	for _, tc := range []struct {
		target  target
		want    []string
		notWant []string
	}{
		{
			target: githubProfile,
			want: []string{
				"(https://github.com/getlantern/.github/blob/main/resources/English.svg)",
				"(https://github.com/getlantern/.github/blob/main/profile/README.zh.md)",
				gitlabExe,
			},
		},
		{
			target:  gitlabProject,
			want:    []string{"(resources/English.svg)", "(./README.zh.md)", gitlabExe},
			notWant: []string{"github.com/getlantern/.github"},
		},
	} {
		t.Run(tc.target.name, func(t *testing.T) {
			dir := filepath.Join(t.TempDir(), "pages")
			require.NoError(t, updateDownloadsPages(dir, tc.target))
			files, err := os.ReadDir(dir)
			require.NoError(t, err)
			require.Len(t, files, 6)
			data, err := os.ReadFile(filepath.Join(dir, "README.md"))
			require.NoError(t, err)
			for _, s := range tc.want {
				require.Contains(t, string(data), s)
			}
			for _, s := range tc.notWant {
				require.NotContains(t, string(data), s)
			}
		})
	}
}

// Translators edit the Markdown links inside these strings, so check that
// every language renders working links.
func TestDownloadsPagesLinks(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "pages")
	require.NoError(t, updateDownloadsPages(dir, githubProfile))
	files, err := os.ReadDir(dir)
	require.NoError(t, err)
	brokenLink := regexp.MustCompile(`\] \(`)
	inPageLink := regexp.MustCompile(`\]\(#([^)]+)\)`)
	for _, file := range files {
		data, err := os.ReadFile(filepath.Join(dir, file.Name()))
		require.NoError(t, err)
		page := string(data)
		require.False(t, brokenLink.MatchString(page),
			"%s: a space between ] and ( breaks the link", file.Name())
		for _, match := range inPageLink.FindAllStringSubmatch(page, -1) {
			require.Contains(t, page, `name="`+match[1]+`"`,
				"%s: link to #%s has no anchor", file.Name(), match[1])
		}
	}
}
