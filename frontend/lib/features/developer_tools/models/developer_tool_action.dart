enum DeveloperToolCategory { predictions, nlp, llm, agents }

class DeveloperToolAction {
  const DeveloperToolAction({
    required this.id,
    required this.title,
    required this.category,
    required this.method,
    required this.path,
    required this.description,
    this.requestHelp,
    this.requiresBody = false,
    this.requiresConfirmation = false,
    this.queryParameters = const <String, String>{},
  });

  final String id;
  final String title;
  final DeveloperToolCategory category;
  final String method;
  final String path;
  final String description;
  final String? requestHelp;
  final bool requiresBody;
  final bool requiresConfirmation;
  final Map<String, String> queryParameters;

  static const List<DeveloperToolAction> actions = <DeveloperToolAction>[
    DeveloperToolAction(
      id: 'prediction-cardiovascular',
      title: 'Cardiovascular prediction',
      category: DeveloperToolCategory.predictions,
      method: 'POST',
      path: '/api/v1/predictions/cardiovascular',
      description: 'Run the cardiovascular classifier with explicit inputs.',
      requestHelp: 'Required: age 18–120, sex 0–1, cp 0–3, trestbps 60–300, chol 80–700, thalach 50–250. Optional: fbs 0–1, restecg 0–2, exang 0–1, oldpeak 0–10, slope 0–2, ca 0–3, thal 1–3.',
      requiresBody: true,
    ),
    DeveloperToolAction(
      id: 'prediction-diabetes',
      title: 'Diabetes prediction',
      category: DeveloperToolCategory.predictions,
      method: 'POST',
      path: '/api/v1/predictions/diabetes',
      description: 'Run the diabetes classifier with explicit inputs.',
      requestHelp: 'Required: glucose 0–500, blood_pressure 0–250, bmi 10–80, diabetes_pedigree 0–3, age 18–120. Optional: gender male/female, pregnancies 0–25 (omit for males), skin_thickness 0–120, insulin 0–1000.',
      requiresBody: true,
    ),
    DeveloperToolAction(
      id: 'prediction-symptoms',
      title: 'Symptom differential',
      category: DeveloperToolCategory.predictions,
      method: 'POST',
      path: '/api/v1/predictions/symptoms',
      description: 'Return the ranked differential for symptoms or text.',
      requestHelp: 'Provide symptoms (a list) or text (non-empty narrative); top_k is 1–20.',
      requiresBody: true,
    ),
    DeveloperToolAction(
      id: 'prediction-feedback',
      title: 'Submit prediction feedback',
      category: DeveloperToolCategory.predictions,
      method: 'POST',
      path: '/api/v1/predictions/feedback',
      description: 'Queue verified labels for future model retraining.',
      requestHelp: 'Required: target_disease cardio/diabetes/symptoms, features object, ground_truth_label. Optional: confidence_at_prediction 0–100, notes.',
      requiresBody: true,
      requiresConfirmation: true,
    ),
    DeveloperToolAction(
      id: 'nlp-ontology',
      title: 'View symptom ontology',
      category: DeveloperToolCategory.nlp,
      method: 'GET',
      path: '/api/v1/nlp/ontology',
      description: 'Read canonical symptoms and active dynamic synonyms.',
    ),
    DeveloperToolAction(
      id: 'nlp-unmapped',
      title: 'View unmapped phrases',
      category: DeveloperToolCategory.nlp,
      method: 'GET',
      path: '/api/v1/nlp/unmapped-phrases',
      description: 'Read phrase candidates pending clinical review.',
      queryParameters: <String, String>{'limit': '50'},
    ),
    DeveloperToolAction(
      id: 'nlp-extract',
      title: 'Extract clinical entities',
      category: DeveloperToolCategory.nlp,
      method: 'POST',
      path: '/api/v1/nlp/extract-entities',
      description: 'Extract positive and negated symptoms from a narrative.',
      requestHelp: 'Required: narrative 3–5000 characters. record_unmapped defaults to true and writes unrecognized phrases to the shared active-learning buffer.',
      requiresBody: true,
    ),
    DeveloperToolAction(
      id: 'nlp-expand',
      title: 'Expand symptom ontology',
      category: DeveloperToolCategory.nlp,
      method: 'POST',
      path: '/api/v1/nlp/expand-ontology',
      description: 'Add a clinician-reviewed synonym to the shared ontology.',
      requestHelp: 'Required: phrase 2–150 characters and canonical_symptom from the active catalog. Optional: clinical_notes.',
      requiresBody: true,
      requiresConfirmation: true,
    ),
    DeveloperToolAction(
      id: 'llm-status',
      title: 'LLM provider status',
      category: DeveloperToolCategory.llm,
      method: 'GET',
      path: '/api/v1/llm/status',
      description: 'Inspect provider availability and cache status.',
    ),
    DeveloperToolAction(
      id: 'llm-test',
      title: 'Test structured LLM output',
      category: DeveloperToolCategory.llm,
      method: 'POST',
      path: '/api/v1/llm/test',
      description: 'Validate structured completion and provider behavior.',
      requestHelp: 'Required here: prompt (3–5000 characters). Optional: provider mock/groq/gemini, model, temperature 0–1, use_cache.',
      requiresBody: true,
    ),
    DeveloperToolAction(
      id: 'agent-symptom',
      title: 'Symptom specialist agent',
      category: DeveloperToolCategory.agents,
      method: 'POST',
      path: '/api/v1/agents/symptom/test',
      description: 'Run a standalone symptom specialist test.',
      requestHelp: 'Fields: symptoms list, severity 1–10, duration_days 0+, notes, age, sex, provider, use_cache.',
      requiresBody: true,
    ),
    DeveloperToolAction(
      id: 'agent-history',
      title: 'Medical history specialist agent',
      category: DeveloperToolCategory.agents,
      method: 'POST',
      path: '/api/v1/agents/medical-history/test',
      description: 'Run a standalone history specialist test.',
      requestHelp: 'Fields: chronic_conditions, current_medications, family_history, past_surgeries, allergies, smoking_status, activity_level, notes, age, sex, active_symptoms, provider, use_cache.',
      requiresBody: true,
    ),
    DeveloperToolAction(
      id: 'agent-laboratory',
      title: 'Laboratory specialist agent',
      category: DeveloperToolCategory.agents,
      method: 'POST',
      path: '/api/v1/agents/laboratory/test',
      description: 'Run a standalone laboratory specialist test.',
      requestHelp: 'Fields: systolic_bp, diastolic_bp, cholesterol values, glucose, hba1c_percent, creatinine, estimated_gfr, test_date, age, sex, provider, use_cache.',
      requiresBody: true,
    ),
    DeveloperToolAction(
      id: 'agent-risk',
      title: 'Risk prediction specialist agent',
      category: DeveloperToolCategory.agents,
      method: 'POST',
      path: '/api/v1/agents/risk-prediction/test',
      description: 'Run a standalone risk ensemble agent test.',
      requestHelp: 'Fields: age, sex, clinical_scores object, ml_predictions object, agent_findings object, provider, use_cache.',
      requiresBody: true,
    ),
    DeveloperToolAction(
      id: 'agent-pipeline',
      title: 'Clinical agent pipeline',
      category: DeveloperToolCategory.agents,
      method: 'POST',
      path: '/api/v1/agents/pipeline/test',
      description: 'Run the multi-agent orchestration test pipeline.',
      requestHelp: 'Fields: patient_demographics, symptoms_data, medical_history_data, laboratory_data, clinical_scores, ml_predictions, provider, use_cache.',
      requiresBody: true,
    ),
  ];
}

bool needsWriteConfirmation(
  DeveloperToolAction action,
  Map<String, dynamic> body,
) {
  if (action.requiresConfirmation) return true;
  return action.id == 'nlp-extract' && body['record_unmapped'] != false;
}
