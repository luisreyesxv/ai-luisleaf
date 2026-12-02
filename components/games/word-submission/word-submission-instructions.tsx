import { Card } from "@/components/ui/card";
import { DrawnHighlight } from "@/components/drawably/drawn-highlight";
import Image from "next/image";

const instructions = [
  {
    title: "Think of a word",
    message: "Choose a word that fits the game.",
    image: "/instructions/idea.svg",
    background: "#FFF4CC",
    highlight: "#FFC928",
  },
  {
    title: "Keep it short",
    message: "Use 40 characters or fewer.",
    image: "/instructions/40.svg",
    background: "#FCE6E5",
    highlight: "#FF7777",
  },
  //   {
  //     title: "One at a time",
  //     message: "Submit each word separately.",
  //     image: "/instructions/one.svg",
  //     background: "#E4F1FA",
  //     highlight: "#48B5E8",
  //   },
  {
    title: "Everyone should know it",
    message: "Everyone should be familiar with it",
    image: "/instructions/familiar.svg",
    background: "#EAF2DF",
    highlight: "#83C94F",
  },
];

export function WordSubmissionInstructions() {
  return (
    <div className="grid grid-cols-4 gap-3 sm:grid-cols-4">
      {instructions.map((instruction) => (
        <Card
          key={instruction.title}
          variant="default"
          className={`flex min-w-0 flex-col gap-2 p-2 text-center bg-[#${instruction.background}]!`}
        >
          <h2 className="flex h-20 w-full shrink-0 items-center justify-center px-2 text-center text-lmd font-black leading-tight tracking-tight text-balance break-words sm:text-base">
            {instruction.title}
          </h2>

          <div className="relative flex aspect-square w-full items-center justify-center">
            <DrawnHighlight
              fill={instruction.highlight}
              width={0.01}
              className="flex size-[95%] items-center justify-center p-1 sm:p-2"
            >
              <div className="relative size-full">
                <Image
                  src={instruction.image}
                  alt=""
                  fill
                  sizes="(max-width: 640px) 25vw, 120px"
                  className="scale-125 object-contain sm:scale-100"
                />
              </div>
            </DrawnHighlight>
          </div>
        </Card>
      ))}
    </div>
  );
}
