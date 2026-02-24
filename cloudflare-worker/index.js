/**
 * SingPractice - Cloudflare Worker
 *
 * R2 버킷의 songs.json을 읽어 iOS 앱에 제공합니다.
 *
 * 배포 방법:
 * 1. wrangler.toml 설정 후 `wrangler deploy`
 * 2. R2 버킷에 songs.json 업로드 (아래 형식 참고)
 * 3. 배포된 Worker URL을 SongService.swift의 workerURL에 입력
 *
 * songs.json 형식:
 * {
 *   "songs": [
 *     {
 *       "id": "saranghessjanahrin",
 *       "title": "사랑했잖아 - 린",
 *       "audioUrl": "https://pub-xxx.r2.dev/사랑했잖아...-린.mp3",
 *       "midiUrl": "https://pub-xxx.r2.dev/사랑했잖아... - 린"
 *     }
 *   ]
 * }
 *
 * wrangler.toml 예시:
 * name = "singpractice-songs"
 * main = "index.js"
 * compatibility_date = "2024-01-01"
 *
 * [[r2_buckets]]
 * binding = "BUCKET"
 * bucket_name = "your-bucket-name"
 */

export default {
    async fetch(request, env) {
        const corsHeaders = {
            'Access-Control-Allow-Origin': '*',
            'Access-Control-Allow-Methods': 'GET, OPTIONS',
            'Access-Control-Allow-Headers': 'Content-Type',
            'Content-Type': 'application/json',
        };

        // CORS preflight
        if (request.method === 'OPTIONS') {
            return new Response(null, { status: 204, headers: corsHeaders });
        }

        if (request.method !== 'GET') {
            return new Response(JSON.stringify({ error: 'Method not allowed' }), {
                status: 405,
                headers: corsHeaders,
            });
        }

        try {
            const object = await env.BUCKET.get('songs.json');

            if (!object) {
                return new Response(JSON.stringify({ error: 'songs.json을 찾을 수 없습니다' }), {
                    status: 404,
                    headers: corsHeaders,
                });
            }

            const body = await object.text();
            return new Response(body, { status: 200, headers: corsHeaders });
        } catch (err) {
            return new Response(JSON.stringify({ error: err.message }), {
                status: 500,
                headers: corsHeaders,
            });
        }
    },
};
