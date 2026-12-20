import { createClient } from "jsr:@supabase/supabase-js@2";
import { createJob } from "../ai-3d/index.ts";
import { createVideoJob } from "../ai-video/index.ts";

for (const service of ["video", "3d"]) {
  Deno.test(`${service} checks the reservation before contacting the provider`, async () => {
    for (
      const [decision, expected] of [
        ["rate_limited", 429],
        ["paused", 503],
        ["invalid", 503],
        ["unavailable", 503],
        ["allowed", service === "video" ? 200 : 202],
      ] as const
    ) {
      const events: string[] = [];
      const db = createClient("https://fixture.invalid", "fixture", {
        auth: { persistSession: false, autoRefreshToken: false },
        global: {
          fetch: async (input, init) => {
            const req = new Request(input, init);
            const path = new URL(req.url).pathname;
            if (path === "/rest/v1/rpc/reserve_beta_operation") {
              const body = await req.json();
              if (body.p_subject !== "owner" || body.p_service !== service) {
                throw new Error("incorrect reservation");
              }
              events.push("reserve");
              return decision === "unavailable"
                ? Response.json({ message: "offline" }, { status: 503 })
                : Response.json(decision);
            }
            if (req.method === "GET" && path === "/rest/v1/ai_3d_jobs") {
              return Response.json([]);
            }
            if (
              req.method !== "POST" || path !== `/rest/v1/ai_${service}_jobs`
            ) {
              throw new Error("unexpected database request");
            }
            events.push("insert");
            return Response.json({
              ...await req.json(),
              artifact: null,
              artifact_path: null,
            }, { status: 201 });
          },
        },
      });
      const submit = async () => {
        events.push("provider");
        return {
          event_id: "video-1",
          jobId: "worker-1",
          status: "queued",
          provider: "demo",
        };
      };
      let status: number;
      try {
        const response = service === "video"
          ? await createVideoJob(
            db,
            "owner",
            {
              capability: "imageToVideo",
              prompt: "fixture",
              duration: "5",
              aspectRatio: "16:9",
              source: "https://fixture.invalid/source.png",
            },
            null,
            { space: () => "https://fixture.hf.space", submit },
          )
          : await createJob(
            db,
            {
              jobId: "job-1",
              projectId: "project-1",
              capability: "textTo3D",
              prompt: "fixture",
              provider: "demo",
              meshQuality: "draft",
              textureMode: "none",
              triangleBudget: 1000,
              seed: 1,
              generatePreview: false,
            },
            { id: "owner", beta: true },
            null,
            submit,
          );
        status = response.status;
      } catch (error) {
        if (
          !(error instanceof Error) || !("status" in error) ||
          typeof error.status !== "number"
        ) throw error;
        status = error.status;
      }
      const order = decision === "allowed"
        ? "reserve,provider,insert"
        : "reserve";
      if (status !== expected || events.join(",") !== order) {
        throw new Error(
          `${decision} returned ${status} with ${events.join(",")}`,
        );
      }
    }
  });
}
