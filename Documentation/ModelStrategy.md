# Local model strategy

No external model files, randomized weights, conversion tools or third-party model licenses are required. Native Vision provides classification, detection, landmarks, saliency, tracking, segmentation and post-capture aesthetics. Apple's installed framework models select available hardware acceleration; the app does not claim that every request runs on the Neural Engine.

Optional Foundation Models uses SystemLanguageModel.default on eligible iOS 26+ devices with model availability. Only pose text is generated on explicit request; deterministic templates provide the fallback. The app does not invoke Private Cloud Compute, a remote language model, a model download API or a tool that controls hardware.

If future work adds a specialized smile, aesthetics, depth or segmentation model, record the exact source, pretrained weights, version, license and commercial redistribution permission; preserve attribution; convert with supported Core ML tools; benchmark size/memory/latency/accuracy on the target iPhone; test uncertainty and fallback; and review privacy. Do not ship empty `.mlmodel` files or advertise randomly initialized weights as useful AI. Smile/eye readiness now uses Apple Core Image CIFaceFeature alongside Vision, without external weights. It remains a confidence-gated heuristic requiring device accuracy evaluation.
