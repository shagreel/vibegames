/**
 * Keeping a drawing small enough for the room to accept it.
 *
 * The database refuses a picture whose base64 is over 500,000 characters, and a
 * refusal is not something a retry can fix — which is how an artist came to
 * report "the iPad did not send all the images and the retry never sent it
 * either". The canvas exports at 2x for a sharp line, which a dense drawing can
 * push past that on its own, so the upload shrinks it here instead.
 */

/** The room's ceiling, with a little room for the JSON around it. */
export const MAX_DRAWING_BASE64 = 460_000;

/** How many characters the picture's base64 takes up. */
export function base64Length(dataURL: string): number {
  return dataURL.length - (dataURL.indexOf(',') + 1);
}

export function fitsRoom(dataURL: string, max = MAX_DRAWING_BASE64): boolean {
  return base64Length(dataURL) <= max;
}

function load(dataURL: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const image = new Image();
    image.onload = () => resolve(image);
    image.onerror = () => reject(new Error('The drawing could not be read'));
    image.src = dataURL;
  });
}

/**
 * The same drawing at a size the room will take: scaled down in steps until it
 * fits, or returned as it was if it already does. Resolves to the best attempt
 * even if the last step still does not fit, so the caller's own limit still has
 * the final say.
 */
export async function fitDrawing(
  dataURL: string,
  max = MAX_DRAWING_BASE64,
): Promise<string> {
  if (!dataURL || fitsRoom(dataURL, max)) return dataURL;

  let image: HTMLImageElement;
  try {
    image = await load(dataURL);
  } catch {
    return dataURL;
  }

  let best = dataURL;
  let scale = 0.85;
  while (Math.max(image.width, image.height) * scale > 320) {
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(image.width * scale));
    canvas.height = Math.max(1, Math.round(image.height * scale));
    const context = canvas.getContext('2d');
    if (!context) break;
    context.fillStyle = '#ffffff';
    context.fillRect(0, 0, canvas.width, canvas.height);
    context.drawImage(image, 0, 0, canvas.width, canvas.height);

    const next = canvas.toDataURL('image/png');
    best = next;
    if (fitsRoom(next, max)) return next;
    scale *= 0.8;
  }
  return best;
}
