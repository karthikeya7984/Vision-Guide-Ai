export function AboutPage() {
  return (
    <div>
      <h1 className="h3">About VisionGuide AI</h1>

      <p>
        VisionGuide AI is a helper for blind and low-vision users. It can take a
        picture, ask a cloud model for a short description, speak the answer, and
        keep recorded routes on a server.
      </p>

      <div className="alert alert-warning" role="note">
        <strong>Limits.</strong> The app is not a mobility aid. It does not
        replace a cane, a guide dog or your own attention. It cannot detect
        obstacles on its own. Scene description needs a network connection and a
        provider key on the server. Browser location is approximate.
      </div>

      <h2 className="h5">Technology</h2>
      <ul>
        <li>Frontend: React, TypeScript, Tailwind CSS and Bootstrap.</li>
        <li>Backend: Express.js on Node.js with TypeScript.</li>
        <li>Data: PostgreSQL for routes and image records.</li>
        <li>Images: S3-compatible object storage, with temporary links.</li>
        <li>Voice: the browser speech API. No audio leaves the device.</li>
      </ul>

      <h2 className="h5">What is stored</h2>
      <p className="mb-0">
        A route stores its name, creation time and its list of location points.
        An analysed picture is stored only when image storage is turned on. The
        server keeps no account data.
      </p>
    </div>
  );
}
