Okinawa.pm Webサイトビルドツール
======================================================

環境構築
--------

    $ git clone git@github.com:OkinawaPM/website.git
    $ cd website
    $ cpm install

`cpm` が未インストールの場合は以下で取得できます。

    $ curl -fsSL https://raw.githubusercontent.com/skaji/cpm/main/cpm -o /usr/local/bin/cpm && chmod +x /usr/local/bin/cpm


タスク一覧
--------

    $ PERL5LIB="$PWD/local/lib/perl5" PATH="$PWD/local/bin:$PATH" daiku -T

記事の確認
--------

    $ git add article/entry/someday.md
    $ git commit -m 何かしらのコミットメッセージ
    $ PERL5LIB="$PWD/local/lib/perl5" PATH="$PWD/local/bin:$PATH" daiku site:build    # サイトをビルド（blog/ に出力）
    $ PERL5LIB="$PWD/local/lib/perl5" PATH="$PWD/local/bin:$PATH" daiku site:preview  # ビルドしたサイトを表示

`CNAME` や `perl_mongers.xml` などの静的ファイルは `public/` に配置されており、ビルド時に `blog/` へコピーされます。

フロントエンドの依存ファイル
--------------------------

Bootstrap 5.3.9 と jQuery 4.1.0 の配布ファイルを `share/static/` に配置しています。バージョンを更新するときは `script/update-frontend-assets.sh` の指定を変更し、次を実行して生成されたファイルをコミットします。

    $ sh script/update-frontend-assets.sh

X / Twitter の投稿カード
--------------------------

記事には投稿の引用本文と著者・日付・リンクを含む `<blockquote class="twitter-tweet">` を置きます。Riji がビルド時に引用を静的なカードに変換するため、公式 `widgets.js` は不要です。ビルド時に X への問い合わせは行いません。取得できた画像やプロフィール画像は `share/static/tweets/` に保存し、投稿 ID と画像の対応を `share/tweet-media.json` で管理します。複数画像はカード内で横スクロールできます。取得できない添付は、記事に残っている引用と元の投稿へのリンクを表示します。共有用の OGP / Twitter Card メタタグとは独立しています。

X ロゴ、情報欄、操作欄は [astro-tweet-card](https://github.com/Talaxy009/astro-tweet-card) の MIT 実装から移植しています（[ライセンス](share/static/licenses/astro-tweet-card.txt)）。リプライ・いいね数と青バッジは取得時点の情報です。件数が不明な場合は「—」を表示し、青バッジは確認できた投稿にのみ表示します。

デプロイ
--------

- `master` ブランチへ push（または PR をマージ）すると、GitHub Actions（`.github/workflows/deploy.yml`）が自動でサイトをビルドし、`gh-pages` ブランチ経由で GitHub Pages（`okinawa.pm.org`）へデプロイします。
- PR を作成・更新すると、GitHub Actions（`.github/workflows/pr-preview.yml`）が `https://okinawa.pm.org/pr-preview/pr-<番号>/` へプレビュー環境を自動デプロイし、PR に URL をコメントします（PR クローズ時に自動削除されます）。

これは少し違うなと感じた場合
    
    $ git reset 'HEAD^'

を行うことで直前のコミットを取消せます！
